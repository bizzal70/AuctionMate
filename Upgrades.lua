local addonName, ns = ...

-- Upgrades: gear the auction house has had for sale (every item with a
-- price AuctionMate or JunkMate knows) that beats what a character wears,
-- judged by the way they're going (their talent path, Specs.lua), for
-- their level now or within a few levels. Goals in a SecondOpinion plan
-- ("Main hand, item level 25") are marked and come first.
--
-- ns.FindUpgrades(char, done) looks through the items a little each frame
-- and calls done(result) once:
--   { list = { { id, link, name, quality, icon, itemLevel, slot, slotWord,
--               from, soon, gain, result, price, priceFrom, plan } },
--     looked, waiting, spec, specFrom, level, goals }

local LOOK_AHEAD = 3        -- levels: "wear at 24" upgrades
local PER_SLOT = 3          -- the best few for each slot
local MIN_GAIN = 0.5        -- weighted points: less isn't worth a trip
local BUDGET_MS = 6

local SLOT_OF = {
    INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
    INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
    INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13, INVTYPE_CLOAK = 15,
    INVTYPE_WEAPON = 16, INVTYPE_WEAPONMAINHAND = 16, INVTYPE_2HWEAPON = 16,
    INVTYPE_WEAPONOFFHAND = 17, INVTYPE_SHIELD = 17, INVTYPE_HOLDABLE = 17,
    INVTYPE_RANGED = 18, INVTYPE_RANGEDRIGHT = 18, INVTYPE_THROWN = 18, INVTYPE_RELIC = 18,
}
local SLOT_WORDS = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [6] = "Waist", [7] = "Legs",
    [8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Ring", [13] = "Trinket", [15] = "Back",
    [16] = "Main hand", [17] = "Off hand", [18] = "Ranged" }
ns.SLOT_ORDER = { 16, 17, 18, 1, 3, 5, 7, 10, 6, 8, 9, 15, 2, 11, 13 }
-- SecondOpinion's plan words for a slot.
local PLAN_SLOTS = { head = 1, neck = 2, shoulder = 3, back = 15, cloak = 15, chest = 5, wrist = 9, hands = 10,
    waist = 6, legs = 7, feet = 8, ring = 11, ring1 = 11, ring2 = 11, finger = 11, trinket = 13, trinket1 = 13,
    trinket2 = 13, mainhand = 16, weapon = 16, offhand = 17, shield = 17, ranged = 18 }

local function Usable(value) return ns.Usable(value) end

-- This character's SecondOpinion plan goals for gear that aren't met yet:
-- { [slot] = { itemLevel, text } }. Only for the character you're on (the
-- plan is keyed by first and last name, as SecondOpinion's folders are).
function ns.PlanGoals()
    local all = type(SecondOpinionPlan) == "table" and SecondOpinionPlan
    if not (all and UnitName) then return nil end
    local first, last = UnitName("player")
    if type(first) ~= "string" then return nil end
    local want = ((last and last ~= "") and (first .. "-" .. last) or first):lower():gsub("[^%w]", "")
    local plan
    for key, value in pairs(all) do
        if type(key) == "string" and type(value) == "table" and key:lower():gsub("[^%w]", "") == want then plan = value end
    end
    if not (plan and type(plan.items) == "table") then return nil end
    local goals
    for _, item in ipairs(plan.items) do
        local slot = type(item) == "table" and type(item.slot) == "string" and PLAN_SLOTS[item.slot:lower():gsub("[^%w]", "")]
        local level = type(item) == "table" and tonumber(item.itemLevel)
        if slot and level then
            goals = goals or {}
            if not goals[slot] or level > goals[slot].itemLevel then
                goals[slot] = { itemLevel = level, text = type(item.text) == "string" and item.text or nil }
            end
        end
    end
    return goals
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

-- Without asking the server: is it gear this class could ever wear?
local function Instant(id, class)
    if not (C_Item and C_Item.GetItemInfoInstant) then return true end
    local ok, itemID, _, _, equipLoc, _, classID, subclassID = pcall(C_Item.GetItemInfoInstant, id)
    if not (ok and itemID) then return true end   -- can't tell yet: look properly
    if not ((classID == 2 or classID == 4) and SLOT_OF[equipLoc]) then return false end
    return ns.GearLevelFor({ classID = classID, subclassID = subclassID, equipLoc = equipLoc, minLevel = 1 }, class) ~= nil
end

-- One item for one character: an upgrade entry, "wait" (the game is still
-- loading it), or nil.
-- `ask`: whether the server may be asked for an item the game hasn't
-- loaded (a few each run: asking for thousands at once is what lags).
local function Look(entry, char, gear, goals, ask)
    if not Instant(entry.id, char.classFile) then return nil end
    local getInfo = C_Item and C_Item.GetItemInfo
    if not getInfo then return nil end
    local ok, name, link, quality, itemLevel, minLevel, _, _, _, equipLoc, icon, _, classID, subclassID = pcall(getInfo, entry.link or entry.id)
    if not (ok and name) then
        if ask and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, entry.id) end
        return "wait"
    end
    local slot = SLOT_OF[equipLoc]
    if not slot or (classID ~= 2 and classID ~= 4) then return nil end
    local from = ns.GearLevelFor({ classID = classID, subclassID = subclassID, equipLoc = equipLoc, minLevel = minLevel }, char.classFile)
    if not from or from > char.level + LOOK_AHEAD then return nil end
    link = entry.link or (type(link) == "string" and link) or ("item:" .. entry.id)
    -- A random-stats item ("of the Eagle") seen only by its number has no
    -- stats here: nothing to judge.
    local stats = ns.ItemStats(link)
    if not stats then return "wait" end
    if not next(stats) then return nil end
    local result = ns.GearCompare(link, equipLoc, gear, char.classFile, char.spec)
    if not result then return "wait" end
    if result.verdict ~= "better" or (result.gain or 0) < MIN_GAIN then return nil end
    local goal = goals and goals[slot]
    return {
        id = entry.id, link = link, name = name, quality = quality, icon = icon, itemLevel = tonumber(itemLevel),
        slot = slot, slotWord = SLOT_WORDS[slot], from = from, soon = from > char.level or nil,
        gain = result.gain or 0, result = result,
        plan = goal and (tonumber(itemLevel) or 0) >= goal.itemLevel or nil,
    }
end

local function Finish(found, char)
    table.sort(found, function(a, b)
        if (a.plan and 1 or 0) ~= (b.plan and 1 or 0) then return a.plan ~= nil end
        if (a.soon and 1 or 0) ~= (b.soon and 1 or 0) then return not a.soon end
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.price < b.price
    end)
    -- The best few for each slot; a cheaper one that does nearly as much
    -- stays, a dearer one that does less goes.
    local bySlot, list = {}, {}
    for _, item in ipairs(found) do
        local kept = bySlot[item.slot] or {}
        bySlot[item.slot] = kept
        local worse = false
        for _, other in ipairs(kept) do
            if other.price <= item.price and other.gain >= item.gain and not (item.plan and not other.plan) then worse = true end
        end
        if not worse and #kept < PER_SLOT then kept[#kept + 1] = item; list[#list + 1] = item end
    end
    return list
end

local job
local cache = {}
-- What each item came to for one character in what they wear (an entry
-- without its price, or false), so looking again only looks at what the
-- game hadn't loaded yet: { [name] = { stamp, items } }.
local memo = {}
local MAX_ASK = 120
function ns.ForgetUpgrades() cache = {}; if ns.ForgetTags then ns.ForgetTags() end end

local function GearStamp(char, gear)
    local parts = { tostring(char.name), tostring(char.level), tostring(char.spec) }
    for slot = 1, 18 do parts[#parts + 1] = type(gear) == "table" and tostring(gear[slot] or "") or "" end
    return table.concat(parts, "|")
end

local function Stamp(char)
    return table.concat({ tostring(char.name), tostring(char.level), tostring(char.spec), tostring(ns.priceVersion or 0) }, "|")
end

-- Looks for upgrades for `char` (one of ns.MyCharacters(); you when nil).
-- done(result) is called once, maybe straight away.
function ns.FindUpgrades(char, done)
    if not char then
        for _, each in ipairs(ns.MyCharacters()) do if each.me then char = each end end
    end
    if not char then
        if not UnitClass then return nil end
        local _, class = UnitClass("player")
        char = { name = UnitName("player"), classFile = class, level = UnitLevel("player") or 1, me = true }
        if ns.MySpec then char.spec = ns.MySpec() end
    end
    local specFrom
    if char.me and ns.MySpec then char.spec, specFrom = ns.MySpec() end
    if char.me and UnitLevel then char.level = tonumber(UnitLevel("player")) or char.level end
    local gear = char.me and ns.WornGear() or char.gear
    local stamp = Stamp(char)
    local cached = cache[char.name]
    if cached and cached.stamp == stamp then done(cached); return end
    if job then job.stop = true end
    local goals = char.me and ns.PlanGoals() or nil
    local candidates, found = Candidates(), {}
    local this = { index = 0, waiting = 0, asked = 0 }
    job = this
    local gearStamp = GearStamp(char, gear)
    local known = memo[char.name]
    if not known or known.stamp ~= gearStamp then known = { stamp = gearStamp, items = {} }; memo[char.name] = known end
    local function Step()
        if this.stop then return end
        local started = Clock()
        while this.index < #candidates do
            this.index = this.index + 1
            local candidate = candidates[this.index]
            local key = candidate.link or candidate.id
            local entry = known.items[key]
            if entry == nil then
                entry = Look(candidate, char, gear, goals, this.asked < MAX_ASK)
                if entry == "wait" then
                    this.waiting = this.waiting + 1
                    this.asked = this.asked + 1
                else
                    known.items[key] = entry or false
                end
            end
            if type(entry) == "table" then
                local price, priceFrom = ns.UsualPrice(entry.id)
                if price then
                    local copy = {}
                    for k, v in pairs(entry) do copy[k] = v end
                    copy.price, copy.priceFrom = price, priceFrom
                    local goal = goals and goals[copy.slot]
                    copy.plan = goal and (copy.itemLevel or 0) >= goal.itemLevel or nil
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
        local result = { list = Finish(found, char), looked = #candidates, waiting = this.waiting, char = char,
            spec = char.spec, specFrom = specFrom or (char.spec and "their talents when you last played them"),
            level = char.level, goals = goals, stamp = stamp, gearKnown = gear ~= nil }
        cache[char.name] = result
        if char.me and ns.ForgetTags then ns.ForgetTags() end
        done(result)
    end
    Step()
end

function ns.UpgradesBusy() return job ~= nil end

-- For the Buy list and tooltips: "plan" when an item meets one of your
-- SecondOpinion plan's gear goals (the right slot, item level enough, and
-- you can wear it now or within a few levels), "best" when it's the top
-- pick for its slot on your Upgrades tab, else nil. And the goal's words.
local tagCache, tagWhen = {}, 0
function ns.UpgradeTag(itemID)
    itemID = tonumber(itemID)
    if not (itemID and C_Item and C_Item.GetItemInfo) then return nil end
    local now = GetTime and GetTime() or 0
    if now - tagWhen > 30 then tagCache, tagWhen = {}, now end
    if tagCache[itemID] ~= nil then return tagCache[itemID] or nil, tagCache[-itemID] end
    local tag, words
    local goals = ns.PlanGoals()
    local ok, name, _, _, itemLevel, minLevel, _, _, _, equipLoc, _, _, classID, subclassID = pcall(C_Item.GetItemInfo, itemID)
    local slot = ok and name and SLOT_OF[equipLoc]
    if slot and goals and goals[slot] and (tonumber(itemLevel) or 0) >= goals[slot].itemLevel then
        if not UnitClass then return nil end
        local _, class = UnitClass("player")
        local from = ns.GearLevelFor({ classID = classID, subclassID = subclassID, equipLoc = equipLoc, minLevel = minLevel }, class)
        local level = tonumber(UnitLevel("player")) or 1
        if from and from <= level + LOOK_AHEAD then
            tag = "plan"
            words = ("Meets your SecondOpinion plan: %s, item level %d or better"):format(SLOT_WORDS[slot], goals[slot].itemLevel)
        end
    end
    if not tag and UnitName then
        local result = cache[UnitName("player")]
        local seen = {}
        for _, item in ipairs(result and result.list or {}) do
            if not seen[item.slot] then
                seen[item.slot] = true
                if item.id == itemID then
                    tag, words = "best", ("Your best %s upgrade here for your path"):format(item.slotWord:lower())
                end
            end
        end
    end
    tagCache[itemID], tagCache[-itemID] = tag or false, words
    return tag, words
end
function ns.ForgetTags() tagCache, tagWhen = {}, 0 end

-- At the auction house: look through the prices for you in the background,
-- so the Buy list can mark your best pick for each slot.
local watch = CreateFrame("Frame")
watch:RegisterEvent("AUCTION_HOUSE_SHOW")
watch:SetScript("OnEvent", function()
    if not (ns.db and ns.db.upgrades ~= false and C_Timer and C_Timer.After) then return end
    C_Timer.After(3, function()
        if InCombatLockdown and InCombatLockdown() then return end
        ns.Try("FindUpgrades", ns.FindUpgrades, nil, function() end)
    end)
end)
