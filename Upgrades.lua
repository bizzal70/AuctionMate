local addonName, ns = ...

-- Upgrades: the gear steps of your SecondOpinion plan ("Main hand, item
-- level 22 or better"), for the character you're on, matched against
-- every item AuctionMate or JunkMate has a price for. An item counts when
-- it fits a goal's slot, reaches its item level, you can wear it now,
-- it's better for your talent path (Specs.lua), and it's never a step
-- back: no less of your main stat, no lighter armour than you wear there.
-- The plan is the one SecondOpinion shows now (its plan file or a pasted
-- plan, from SecondOpinion_ActivePlan, 0.9.4+: SecondOpinion owns it);
-- a goal you already meet is done.
--
-- ns.FindUpgrades(done) looks through the items a little each frame and
-- calls done(result) once:
--   { plan, goals, list = { { id, link, name, quality, icon, itemLevel,
--     slot, slotWord, from, soon, gain, result, price, priceFrom, priceSeen } },
--     looked, waiting, spec, specFrom, level, noPlan }

local PER_SLOT = 3          -- the best few for each goal
local CHOICES_PER_SLOT = 6  -- for your AI to choose among (SecondOpinion's report)
local BUDGET_MS = 6
local MAX_ASK = 120         -- unloaded items asked of the server per look

local SLOT_OF = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
    INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
    INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13, INVTYPE_CLOAK = 15,
    INVTYPE_WEAPON = 16, INVTYPE_WEAPONMAINHAND = 16, INVTYPE_2HWEAPON = 16,
    INVTYPE_WEAPONOFFHAND = 17, INVTYPE_SHIELD = 17, INVTYPE_HOLDABLE = 17,
    INVTYPE_RANGED = 18, INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18, INVTYPE_RELIC = 18,
}
local SLOT_WORDS = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs",
    [8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2",
    [15] = "Back", [16] = "Main hand", [17] = "Off hand", [18] = "Ranged" }
ns.SLOT_ORDER = { 16, 17, 18, 1, 3, 5, 7, 10, 6, 8, 9, 15, 2, 11, 12, 13, 14 }
-- SecondOpinion's slot words to where it's worn.
local PLAN_SLOTS = { head = 1, neck = 2, shoulder = 3, back = 15, cloak = 15, chest = 5, wrist = 9, hands = 10,
    waist = 6, legs = 7, feet = 8, ring = 11, ring1 = 11, ring2 = 12, finger = 11, trinket = 13, trinket1 = 13,
    trinket2 = 14, mainhand = 16, weapon = 16, offhand = 17, shield = 17, ranged = 18 }
-- Both rings take any ring; both trinket places any trinket.
local GROUP = { [12] = 11, [14] = 13 }
local function Group(slot) return GROUP[slot] or slot end

-- The item level of what you wear in a slot, or nil for an empty one; nil
-- and true while the game is still loading it (just after login).
local function WornLevel(slot)
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    if type(link) ~= "string" then return nil end
    if C_Item and C_Item.GetDetailedItemLevelInfo then
        local ok, level = pcall(C_Item.GetDetailedItemLevelInfo, link)
        if ok and (tonumber(level) or 0) > 0 then return tonumber(level) end
    end
    local ok, name, _, _, level = pcall(C_Item.GetItemInfo, link)
    if ok and name and (tonumber(level) or 0) > 0 then return tonumber(level) end
    return nil, true
end

-- The plan you follow now and its gear goals, each with where it's worn
-- and whether you already meet it:
--   { by, written, pasted, goals = { { slot, word, itemLevel, text, why,
--     worn = item level worn (nil: empty), met } }, open = goals not met }
-- or nil and why ("no SecondOpinion", "no plan", "no gear goals").
function ns.ActivePlan()
    -- SecondOpinion owns the plan: only what it hands over counts.
    if type(SecondOpinion_ActivePlan) ~= "function" then return nil, "no SecondOpinion" end
    local ok, got = pcall(SecondOpinion_ActivePlan)
    local plan = ok and type(got) == "table" and got or nil
    if not plan then return nil, "no plan" end
    local out = { by = plan.by, written = plan.written, pasted = plan.pasted, goals = {}, open = 0 }
    local seen = {}
    for _, goal in ipairs(type(plan.goals) == "table" and plan.goals or {}) do
        local slot = PLAN_SLOTS[tostring(goal.slot):lower():gsub("[^%w]", "")]
        local level = tonumber(goal.itemLevel)
        if slot and level and not seen[slot] then
            seen[slot] = true
            local worn, loading = WornLevel(slot)
            local met = worn ~= nil and worn >= level
            if loading then out.loading = (out.loading or 0) + 1 end
            -- The AI's picks for this goal (item numbers, best first).
            local picks, rank = {}, {}
            for _, id in ipairs(type(goal.picks) == "table" and goal.picks or {}) do
                id = tonumber(id)
                if id and not rank[id] then picks[#picks + 1] = id; rank[id] = #picks end
            end
            out.goals[#out.goals + 1] = { slot = slot, word = SLOT_WORDS[slot], itemLevel = level,
                text = goal.text, why = goal.why, worn = worn, loading = loading, met = met, picks = picks, pickRank = rank }
            if not met and not loading then out.open = out.open + 1 end
        end
    end
    if #out.goals == 0 then return out, "no gear goals" end
    return out
end

-- The goals not met yet for the slot an item goes in: the lowest item
-- level that meets one, or nil.
local function Wanted(plan, slot)
    local need, which
    for _, goal in ipairs(plan and plan.goals or {}) do
        if not goal.met and not goal.loading and Group(goal.slot) == slot and (not need or goal.itemLevel < need) then need, which = goal.itemLevel, goal end
    end
    return need, which
end

-- Every item with a price here: { { id, link } }. Full links (random "of
-- the Bear" stats) from auctions seen come too.
local function Candidates()
    local seen, list = {}, {}
    local function Add(id, link)
        id = tonumber(id)
        if not id then return end
        local key = link or id
        if seen[key] then return end
        seen[key] = true
        list[#list + 1] = { id = id, link = link }
    end
    local realm = ns.RealmKey()
    for id in pairs(ns.LatestStore()) do Add(id) end
    local history = type(ns.db.history) == "table" and ns.db.history[realm]
    for id in pairs(type(history) == "table" and history or {}) do Add(id) end
    local junk = type(JunkMateDB) == "table" and type(JunkMateDB.auction) == "table" and JunkMateDB.auction[realm]
    for id in pairs(type(junk) == "table" and type(junk.prices) == "table" and junk.prices or {}) do Add(id) end
    for name, link in pairs(type(ns.db.linkByName) == "table" and ns.db.linkByName or {}) do
        if name ~= "count" and type(link) == "string" then Add(link:match("item:(%d+)"), link) end
    end
    return list
end

local function Clock()
    return debugprofilestop and debugprofilestop() or (GetTime and GetTime() * 1000) or 0
end

-- Without asking the server: the slot of gear this class could ever wear,
-- false for anything else, true when the game can't say yet.
local function Instant(id, class)
    if not (C_Item and C_Item.GetItemInfoInstant) then return true end
    local ok, itemID, _, _, equipLoc, _, classID, subclassID = pcall(C_Item.GetItemInfoInstant, id)
    if not (ok and itemID) then return true end
    if not ((classID == 2 or classID == 4) and SLOT_OF[equipLoc]) then return false end
    if ns.GearLevelFor({ classID = classID, subclassID = subclassID, equipLoc = equipLoc, minLevel = 1 }, class) == nil then return false end
    return SLOT_OF[equipLoc]
end

-- One item: an entry (without its price), "wait" (the game is still
-- loading it), or nil. `ask`: whether the server may be asked for it.
-- Never a step back for your path, whatever the score says: no less of
-- your main stat (Strength for Retribution) than you wear, and no lighter
-- armour than you wear there (no leather for a paladin in mail).
local MAIN_WORD = { str = "STRENGTH", agi = "AGILITY", int = "INTELLECT" }
local NO_ARMOUR_TYPE = { INVTYPE_CLOAK = true, INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true,
    INVTYPE_HOLDABLE = true, INVTYPE_SHIELD = true, INVTYPE_RELIC = true }
local function Amount(stats, word)
    local sum = 0
    for key, value in pairs(stats or {}) do
        if tostring(key):upper():find(word, 1, true) then sum = sum + (tonumber(value) or 0) end
    end
    return sum
end
local function ArmourType(classID, subclassID, equipLoc)
    if classID ~= 4 or NO_ARMOUR_TYPE[equipLoc] then return nil end
    local sub = tonumber(subclassID)
    return sub and sub >= 1 and sub <= 4 and sub or nil   -- cloth 1, leather 2, mail 3, plate 4
end
function ns.FitsPath(stats, worn, weights, classID, subclassID, equipLoc, wornLink)
    if type(weights) == "table" then
        local main, top
        for kind in pairs(MAIN_WORD) do
            local weight = tonumber(weights[kind]) or 0
            if weight > 0 and (not top or weight > top) then main, top = kind, weight end
        end
        if main and Amount(stats, MAIN_WORD[main]) < Amount(worn, MAIN_WORD[main]) then return false end
    end
    local mine = ArmourType(classID, subclassID, equipLoc)
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if mine and type(wornLink) == "string" and instant then
        local ok, _, _, _, wornLoc, _, wornClass, wornSub = pcall(instant, wornLink)
        local theirs = ok and ArmourType(wornClass, wornSub, wornLoc)
        if theirs and mine < theirs then return false end
    end
    return true
end

local function Look(entry, me, gear, plan, ask)
    local quick = Instant(entry.id, me.classFile)
    if not quick then return nil end
    if quick ~= true and not Wanted(plan, quick) then return nil end   -- not a slot the plan asks for
    local getInfo = C_Item and C_Item.GetItemInfo
    if not getInfo then return nil end
    local ok, name, link, quality, itemLevel, minLevel, _, _, _, equipLoc, icon, _, classID, subclassID = pcall(getInfo, entry.link or entry.id)
    if not (ok and name) then
        if ask and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, entry.id) end
        return "wait"
    end
    local slot = SLOT_OF[equipLoc]
    if not slot or (classID ~= 2 and classID ~= 4) then return nil end
    local need, goal = Wanted(plan, slot)
    if not need then return nil end
    -- Your AI picked it for this goal: it counts, whatever the score says.
    local pick = goal and goal.pickRank and goal.pickRank[tonumber(entry.id)]
    if not pick and (tonumber(itemLevel) or 0) < need then return nil end
    local from = ns.GearLevelFor({ classID = classID, subclassID = subclassID, equipLoc = equipLoc, minLevel = minLevel }, me.classFile)
    if not from or from > me.level then return nil end   -- only what you can wear now
    link = entry.link or (type(link) == "string" and link) or ("item:" .. entry.id)
    -- A random-stats item ("of the Eagle") seen only by its number has no
    -- stats here: nothing to judge.
    local stats = ns.ItemStats(link)
    if not stats then return "wait" end
    if not next(stats) and not pick then return nil end
    local result = ns.GearCompare(link, equipLoc, gear, me.classFile, me.spec)
    if not result then return "wait" end
    -- Item level alone isn't enough: it has to be no worse for your path.
    if not pick then
        if result.verdict == "worse" or (result.gain or 0) <= 0 then return nil end
        if ns.CostsShield(me.spec, equipLoc) then return nil end
        if not ns.FitsPath(stats, ns.WornStats(equipLoc, gear), ns.SpecWeights and ns.SpecWeights(me.spec),
            classID, subclassID, equipLoc, gear[slot]) then return nil end
    end
    return {
        id = entry.id, link = link, name = name, quality = quality, icon = icon, itemLevel = tonumber(itemLevel),
        slot = slot, slotWord = SLOT_WORDS[slot], from = from, soon = from > me.level or nil,
        gain = result.gain or 0, result = result, goal = goal, spec = me.spec, pick = pick,
    }
end

local function Finish(found)
    table.sort(found, function(a, b)
        -- Your AI's picks first, in its order.
        if (a.pick or 999) ~= (b.pick or 999) then return (a.pick or 999) < (b.pick or 999) end
        if (a.soon and 1 or 0) ~= (b.soon and 1 or 0) then return not a.soon end
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.price < b.price
    end)
    -- The best few for each goal; a cheaper one that does nearly as much
    -- stays, a dearer one that does no more goes.
    local bySlot, list, seenPick = {}, {}, {}
    for _, item in ipairs(found) do
        local kept = bySlot[item.slot] or {}
        bySlot[item.slot] = kept
        local worse = false
        -- Your AI's picks are always shown (once each: an item can be known
        -- both by its number and by a full link), beside the best few below.
        if item.pick then
            if not seenPick[item.id] then list[#list + 1] = item end
            seenPick[item.id] = true
            worse = true
        end
        for _, other in ipairs(kept) do
            if other.price <= item.price and other.gain >= item.gain then worse = true end
        end
        if not worse and #kept < PER_SLOT then kept[#kept + 1] = item; list[#list + 1] = item end
    end
    return list
end

local job
local cache                 -- the last result
local memo = { stamp = nil, items = {} }   -- what each item came to, for this plan and gear
function ns.ForgetUpgrades() cache = nil; if ns.ForgetTags then ns.ForgetTags() end end

local function Me()
    if not (UnitClass and UnitName) then return nil end
    local _, class = UnitClass("player")
    local me = { name = UnitName("player"), classFile = class, level = tonumber(UnitLevel and UnitLevel("player")) or 1, me = true }
    local from
    if ns.MySpec then me.spec, from = ns.MySpec() end
    return me, from
end

local function Stamp(me, gear, plan)
    local parts = { tostring(me.name), tostring(me.level), tostring(me.spec) }
    for slot = 1, 18 do parts[#parts + 1] = type(gear) == "table" and tostring(gear[slot] or "") or "" end
    for _, goal in ipairs(plan.goals) do
        parts[#parts + 1] = goal.slot .. ":" .. goal.itemLevel .. (goal.met and "+" or goal.loading and "?" or "") .. ":" .. table.concat(goal.picks or {}, ",")
    end
    return table.concat(parts, "|")
end

-- Looks for items that meet your plan's open gear goals. done(result) is
-- called once, maybe straight away.
function ns.FindUpgrades(done)
    local me, specFrom = Me()
    if not me then return end
    local plan, why = ns.ActivePlan()
    local base = { plan = plan, goals = plan and plan.goals or {}, list = {}, looked = 0, waiting = 0,
        spec = me.spec, specFrom = specFrom, level = me.level, me = me }
    if not plan or why or plan.open == 0 then
        base.noPlan = why or (plan and (plan.loading and "loading" or plan.open == 0 and "all met")) or "no plan"
        -- What you wear is still loading: ask again in a moment.
        if base.noPlan == "loading" then base.waiting = plan.loading end
        cache = nil
        done(base)
        return
    end
    local gear = ns.WornGear()
    local stamp = Stamp(me, gear, plan)
    local version = tostring(ns.priceVersion or 0)
    if cache and cache.stamp == stamp and cache.version == version then done(cache); return end
    -- A look already under way for the same plan, gear and prices: wait for
    -- it rather than stop it (the tab, the background look and SecondOpinion
    -- can all ask at once). A look for something older is stopped, and
    -- whoever waited on it waits on the new one.
    local waiters = { done }
    if job then
        if job.stamp == stamp and job.version == version then
            job.waiters[#job.waiters + 1] = done
            return
        end
        for _, waiter in ipairs(job.waiters) do waiters[#waiters + 1] = waiter end
        job.stop = true
    end
    if memo.stamp ~= stamp then memo = { stamp = stamp, items = {} } end
    local known = memo
    local candidates, found = Candidates(), {}
    local this = { index = 0, waiting = 0, asked = 0, stamp = stamp, version = version, waiters = waiters }
    job = this
    local function Step()
        if this.stop then return end
        local started = Clock()
        while this.index < #candidates do
            this.index = this.index + 1
            local candidate = candidates[this.index]
            local key = candidate.link or candidate.id
            local entry = known.items[key]
            if entry == nil then
                entry = Look(candidate, me, gear, plan, this.asked < MAX_ASK)
                if entry == "wait" then
                    this.waiting = this.waiting + 1
                    this.asked = this.asked + 1
                else
                    known.items[key] = entry or false
                end
            end
            if type(entry) == "table" then
                local price, priceFrom, _, priceSeen = ns.UsualPrice(entry.id, entry.link)
                -- Only other endings of it seen for sale: said so in the list.
                local other = not price and ns.OtherVersions(entry.id, entry.link) or nil
                price = price or other
                if price then
                    local copy = {}
                    for k, v in pairs(entry) do copy[k] = v end
                    copy.priceOther = other ~= nil
                    copy.price, copy.priceFrom, copy.priceSeen = price, priceFrom, priceSeen
                    -- The goal as the plan has it now (its words can change).
                    local _, goal = Wanted(plan, copy.slot)
                    copy.goal = goal or copy.goal
                    found[#found + 1] = copy
                end
            end
            if this.index % 25 == 0 and Clock() - started > BUDGET_MS then break end
        end
        if this.index < #candidates and C_Timer and C_Timer.After then
            C_Timer.After(0, function() ns.Try("FindUpgrades", Step) end)
            return
        end
        if job == this then job = nil end
        base.list, base.looked, base.waiting, base.stamp, base.version = Finish(found), #candidates, this.waiting + (plan.loading or 0), stamp, version
        -- For SecondOpinion's report: the best several for each goal (found
        -- is sorted now), so your AI can choose among them.
        local choices, per = {}, {}
        for _, item in ipairs(found) do
            per[item.slot] = (per[item.slot] or 0) + 1
            if per[item.slot] <= CHOICES_PER_SLOT or item.pick then choices[#choices + 1] = item end
        end
        base.choices, base.when = choices, date and date("%Y-%m-%d %H:%M") or nil
        cache = base
        if ns.ForgetTags then ns.ForgetTags() end
        for _, waiter in ipairs(this.waiters) do ns.Try("FindUpgrades done", waiter, base) end
    end
    Step()
end

function ns.UpgradesBusy() return job ~= nil end

-- For the Buy list and tooltips: "plan" when an item meets an open gear
-- goal of your plan (the slot, the item level, you can wear it now or in
-- a few levels, and it's no worse for your path), else nil; and the words.
-- Why an item was picked, in a few short lines for its tooltip:
-- the goal it meets, what it adds for your path, and the plan's reason.
function ns.UpgradeReason(entry)
    local goal = entry and entry.goal
    if not goal then return nil end
    local lines = {}
    if entry.pick then
        lines[1] = ("Your AI's pick %s for your plan's %s goal (item level %d+, you wear %s); this is %d."):format(
            entry.pick == 1 and "first" or ("#" .. entry.pick), goal.word, goal.itemLevel, goal.worn and tostring(goal.worn) or "nothing", entry.itemLevel or 0)
    else
        lines[1] = ("Why this: your plan wants %s item level %d+ (you wear %s); this is %d."):format(
            goal.word, goal.itemLevel, goal.worn and tostring(goal.worn) or "nothing", entry.itemLevel or 0)
    end
    local gains = {}
    for _, stat in ipairs(entry.result and entry.result.stats or {}) do
        if stat.up and #gains < 3 then gains[#gains + 1] = stat.text end
    end
    local path = entry.spec and ns.SpecWords(entry.spec)
    if entry.result and entry.result.empty then
        lines[2] = "Fills an empty slot" .. (path and (", with stats " .. path .. " uses.") or ".")
    elseif #gains > 0 then
        lines[2] = (path and ("Good for " .. path .. ": ") or "Adds ") .. table.concat(gains, ", ") .. "."
    end
    if type(goal.why) == "string" and goal.why ~= "" then lines[#lines + 1] = "Plan: " .. goal.why end
    return lines
end

local tagCache, tagWhen = {}, 0
function ns.UpgradeTag(itemID)
    itemID = tonumber(itemID)
    if not (itemID and C_Item and C_Item.GetItemInfo and UnitClass) then return nil end
    local now = GetTime and GetTime() or 0
    if now - tagWhen > 30 then tagCache, tagWhen = {}, now end
    if tagCache[itemID] ~= nil then return tagCache[itemID] or nil, tagCache[-itemID] end
    local tag, words
    local plan, why = ns.ActivePlan()
    if plan and not why and plan.open > 0 then
        local me = Me()
        local entry = me and Look({ id = itemID }, me, ns.WornGear(), plan, false)
        if type(entry) == "table" then
            tag = "plan"
            words = table.concat(ns.UpgradeReason(entry) or { "Meets a gear goal in your SecondOpinion plan." }, "\n")
        elseif entry == "wait" then
            return nil   -- ask again once the game has it
        end
    end
    tagCache[itemID], tagCache[-itemID] = tag or false, words
    return tag, words
end
function ns.ForgetTags() tagCache, tagWhen = {}, 0 end

-- For SecondOpinion's report (its "Gear for sale" part): the items that
-- meet each open gear goal of your plan, best for your path first, so the
-- AI you ask can choose. Nil while AuctionMate is still looking (it starts
-- looking when asked, so a second ask a few seconds later has them):
--   { when, looked, goals = { { word, itemLevel, worn, picks,
--     items = { { id, name, itemLevel, price, change, pick } } } } }
local function Plain(text) return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local lastSettle = -100
function AuctionMate_GearChoices()
    if not (cache and cache.choices) then
        if not job then pcall(ns.FindUpgrades, function() end) end
        if not (cache and cache.choices) then return nil end
    end
    local result = cache
    -- Items still loading: look again (only at those) for next time.
    local now = GetTime and GetTime() or 0
    if (result.waiting or 0) > 0 and not job and now - lastSettle > 5 then
        lastSettle = now
        cache = nil
        pcall(ns.FindUpgrades, function() end)
    end
    local out = { when = result.when, looked = result.looked, waiting = result.waiting, goals = {} }
    local bySlot = {}
    for _, goal in ipairs(result.goals or {}) do
        if not goal.met and not goal.loading then
            local copy = { word = goal.word, itemLevel = goal.itemLevel, worn = goal.worn, picks = goal.picks, items = {} }
            out.goals[#out.goals + 1] = copy
            bySlot[Group(goal.slot)] = bySlot[Group(goal.slot)] or copy
        end
    end
    for _, item in ipairs(result.choices) do
        local goal = bySlot[item.slot]
        if goal then
            local ok, change = pcall(ns.CompareText, item.result)
            goal.items[#goal.items + 1] = { id = item.id, name = item.name, itemLevel = item.itemLevel,
                price = item.price, change = ok and Plain(change) or "", pick = item.pick }
        end
    end
    return out
end

-- After login, while your plan has open gear goals: keep looking, a few
-- seconds apart, until the items the game was still loading are in, so
-- SecondOpinion's report (and the Upgrades tab) has the full list.
local function Settle(pass)
    if pass > 20 or job then return end
    ns.FindUpgrades(function(result)
        if (result.waiting or 0) > 0 and (not result.noPlan or result.noPlan == "loading") and C_Timer and C_Timer.After then
            C_Timer.After(5, function()
                if cache == result then cache = nil end
                ns.Try("SettleUpgrades", Settle, pass + 1)
            end)
        end
    end)
end
if CreateFrame and C_Timer and C_Timer.After then
    local settle = CreateFrame("Frame")
    settle:RegisterEvent("PLAYER_ENTERING_WORLD")
    settle:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        C_Timer.After(20, function() ns.Try("SettleUpgrades", Settle, 1) end)
    end)
end
