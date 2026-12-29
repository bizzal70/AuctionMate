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
-- Beside the plan (or without one): the best buy for every slot, by your
-- talents and your gold (ns.BestBuys, at the end). Asked for with `all`,
-- as the Upgrades tab does.
--
-- And the same for another of your characters (`char`, from
-- ns.MyCharacters): by the gear, level and talents they last had, with no
-- plan (SecondOpinion's is for the one you're on). What you buy for them is
-- kept as a gift until they have it (the end of this file).
--
-- ns.FindUpgrades(done, all, char) looks through the items a little each frame and
-- calls done(result) once:
--   { plan, goals, list = { { id, link, name, quality, icon, itemLevel,
--     slot, slotWord, from, soon, gain, result, price, priceFrom, priceSeen } },
--     looked, waiting, spec, specFrom, level, noPlan }

local PER_SLOT = 3          -- the best few for each goal
local CHOICES_PER_SLOT = 6  -- for your AI to choose among (SecondOpinion's report)
local BUDGET_MS = 6
local MAX_ASK = 120         -- unloaded items asked of the server per look
local AHEAD = 10            -- levels ahead a slot with nothing for now looks
local NEARLY = 0.75         -- "best value": the cheapest that does this much of the best one's good
local EMPTY_PLAN = { goals = {}, open = 0 }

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

-- Every item with a price here: { { id, key, link, ask } }. A random ending
-- ("of the Bear") has a price of its own, under "itemID:bonus": its full
-- link if one was seen, else `ask`, what the game is asked for that ending
-- by (the same fields as its own links: the 13th counts the bonuses).
local function Candidates()
    local seen, list, links = {}, {}, {}
    for name, link in pairs(type(ns.db.linkByName) == "table" and ns.db.linkByName or {}) do
        if name ~= "count" and type(link) == "string" then
            local id = tonumber(link:match("item:(%d+)"))
            if id then links[ns.VersionKey(id, link) or id] = link end
        end
    end
    local level = tonumber(UnitLevel and UnitLevel("player")) or 1
    local function Add(key)
        if seen[key] then return end
        seen[key] = true
        if type(key) == "number" then
            list[#list + 1] = { id = key, key = key, link = links[key] }
        elseif type(key) == "string" then
            local id, bonus = key:match("^(%d+):(%d+)$")
            if id then
                list[#list + 1] = { id = tonumber(id), key = key, version = true, link = links[key],
                    ask = ("item:%s::::::::%d::::1:%s::::::"):format(id, level, bonus) }
            end
        end
    end
    local realm = ns.RealmKey()
    for id in pairs(ns.LatestStore()) do Add(id) end
    local history = type(ns.db.history) == "table" and ns.db.history[realm]
    for id in pairs(type(history) == "table" and history or {}) do Add(id) end
    local junk = type(JunkMateDB) == "table" and type(JunkMateDB.auction) == "table" and JunkMateDB.auction[realm]
    for id in pairs(type(junk) == "table" and type(junk.prices) == "table" and junk.prices or {}) do Add(id) end
    for key in pairs(links) do Add(key) end
    -- An item with random endings is listed under its plain number too, at
    -- the price of its cheapest ending: no item anyone can buy, so nothing
    -- to judge ("Sage's Circlet, +36 Armor", seen 28 Dec 2026).
    local endings, real = {}, {}
    for _, candidate in ipairs(list) do if candidate.version then endings[candidate.id] = true end end
    for _, candidate in ipairs(list) do
        if candidate.version or not endings[candidate.id] then real[#real + 1] = candidate end
    end
    return real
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

-- `all`: for any slot, and up to AHEAD levels ahead; else only what meets a
-- goal of the plan. Gear you can wear that's no better gives its slot's
-- number, so an empty slot can say whether there was anything at all.
local function TwoHander(link)
    local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
    if type(link) ~= "string" or not instant then return false end
    local ok, _, _, _, equipLoc = pcall(instant, link)
    return ok and equipLoc == "INVTYPE_2HWEAPON"
end
local ONE_HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }

-- Whether this character may wear it: the game writes what stops them in red
-- on the item's tooltip (a profession, a weapon not trained, a class).
-- Reaching the level isn't counted, that's shown. Nil while it's loading.
local function Allowed(link, subType, soon)
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return true end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    if not (ok and type(data) == "table" and type(data.lines) == "table") then return true end
    local function Red(color)
        return type(color) == "table" and ns.Usable(color.r) and type(color.r) == "number" and color.r > 0.9
            and (tonumber(color.g) or 1) < 0.25 and (tonumber(color.b) or 1) < 0.25
    end
    local level = type(ITEM_MIN_LEVEL) == "string" and ITEM_MIN_LEVEL:match("^[^%%]+") or "Requires Level"
    for _, line in ipairs(data.lines) do
        local left = type(line) == "table" and ns.Usable(line.leftText) and type(line.leftText) == "string" and line.leftText or ""
        if RETRIEVING_ITEM_INFO and left == RETRIEVING_ITEM_INFO then return nil end
        if type(line) == "table" and (Red(line.leftColor) or Red(line.rightColor)) then
            -- Later: its level, and heavier armour that comes with it.
            local later = soon and (left:find(level, 1, true) == 1 or (subType and (left == subType or line.rightText == subType)))
            if not later then return false end
        end
    end
    return true
end

-- The same for another of your characters. The game's red is about the one
-- you're on, so only what the words say counts: a profession (nobody says
-- which ones they have here), or a class that isn't theirs.
local function Before(text) return type(text) == "string" and text:match("^[^%%]+") or nil end
local refused   -- the words that ruled the last item out
-- What an item asks of whoever wears it, besides a level: those lines, ""
-- for nothing, nil while it's loading. The same for every character.
local function Needs(link)
    if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return "" end
    local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
    if not (ok and type(data) == "table" and type(data.lines) == "table") then return "" end
    local level, needs = Before(ITEM_MIN_LEVEL) or "Requires Level", Before(ITEM_REQ_SKILL) or "Requires "
    local classes, found = Before(ITEM_CLASSES_ALLOWED) or "Classes: ", {}
    for _, line in ipairs(data.lines) do
        local left = type(line) == "table" and ns.Usable(line.leftText) and type(line.leftText) == "string" and line.leftText or ""
        if RETRIEVING_ITEM_INFO and left == RETRIEVING_ITEM_INFO then return nil end
        if (left:find(needs, 1, true) == 1 and left:find(level, 1, true) ~= 1) or left:find(classes, 1, true) == 1 then found[#found + 1] = left end
    end
    return table.concat(found, "~")
end
local function AllowedFor(words, char)
    local classes = Before(ITEM_CLASSES_ALLOWED) or "Classes: "
    local own = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE[char.classFile]
    for left in words:gmatch("[^~]+") do
        if left:find(classes, 1, true) ~= 1 or (own and not left:find(own, 1, true)) then refused = left return false end
    end
    return true
end

-- What each piece of gear is, kept between visits: the game takes minutes to
-- load thousands of items, every time (28 Dec 2026). Only used while the
-- game hasn't loaded the item. db.itemFacts = { build, locale, items = {
-- [key] = "quality;item level;level;what it needs;name;stat=value,..." } }
local function Facts()
    local ok, _, build = pcall(GetBuildInfo or error)
    build = ok and tostring(build) or "?"
    local locale = GetLocale and GetLocale() or "?"
    local kept = type(ns.db.itemFacts) == "table" and ns.db.itemFacts or nil
    if not kept or kept.build ~= build or kept.locale ~= locale or type(kept.items) ~= "table" then
        kept = { build = build, locale = locale, items = {} }
        ns.db.itemFacts = kept
    end
    return kept.items
end
local function Remember(facts, key, f)
    local stats = {}
    for stat, value in pairs(f.stats) do
        value = tonumber(value)
        if value then stats[#stats + 1] = tostring(stat):gsub("^ITEM_MOD_(.+)_SHORT$", "%%%1") .. "=" .. tostring(math.floor(value * 1000 + 0.5) / 1000) end
    end
    table.sort(stats)
    stats[#stats + 1] = "$=" .. (tonumber(f.sell) or 0)   -- what a vendor pays (1.22.0)
    local old = facts[key]
    local needs = f.needs or (type(old) == "string" and old:match("^[^;]*;[^;]*;[^;]*;([^;]*);")) or "?"
    if f.needs == "" then needs = "-" elseif f.needs then needs = f.needs:gsub(";", ",") end
    facts[key] = ("%d;%d;%d;%s;%s;%s"):format(tonumber(f.quality) or 1, tonumber(f.itemLevel) or 0, tonumber(f.minLevel) or 0,
        needs, (tostring(f.name):gsub(";", ",")), table.concat(stats, ","))
end
local function Recall(facts, entry)
    local quality, itemLevel, minLevel, needs, name, list
    if type(facts[entry.key]) == "string" then
        quality, itemLevel, minLevel, needs, name, list = facts[entry.key]:match("^(%d+);(%d+);(%d+);([^;]*);([^;]*);(.*)$")
    end
    if not name then return nil end
    local ok, id, _, subType, equipLoc, icon, classID, subclassID = pcall(C_Item.GetItemInfoInstant or error, entry.id)
    if not (ok and id) then return nil end
    local stats = {}
    for stat, value in list:gmatch("([^=,]+)=([^,]+)") do
        stats[(stat:gsub("^%%(.+)$", "ITEM_MOD_%1_SHORT"))] = tonumber(value)
    end
    local sell = stats["$"]
    stats["$"] = nil
    if needs == "?" then needs = nil elseif needs == "-" then needs = "" end
    return { old = true, name = name, quality = tonumber(quality), itemLevel = tonumber(itemLevel), minLevel = tonumber(minLevel), needs = needs,
        subType = subType, equipLoc = equipLoc, icon = icon, classID = classID, subclassID = subclassID, stats = stats, sell = sell,
        link = entry.link or ("|cffffffff|H%s|h[%s]|h|r"):format(entry.ask or ("item:" .. entry.id), name) }
end

-- Asked of the server lately: not again for half a minute, so each look asks
-- for the next ones. (Every random ending of an item shares its number.)
local askedFor, ASK_AGAIN = {}, 30
-- What the game answered for the ones asked for: arrived, or how often it
-- failed; and what the items still loading wait for (saved, to look into).
local arrived, failed, tally, waitsFor = {}, {}, { asked = 0, came = 0, failed = 0 }, nil
local TURN = 300   -- items not loaded that are looked up anyway, per look, in turns
if CreateFrame then
    local loads = CreateFrame("Frame")
    pcall(loads.RegisterEvent, loads, "ITEM_DATA_LOAD_RESULT")
    loads:SetScript("OnEvent", function(_, _, id, success)
        if not (ns.Usable(id) and askedFor[id]) then return end
        if success then
            if not arrived[id] then tally.came = tally.came + 1 end
            arrived[id], failed[id] = true, nil
        else failed[id], tally.failed = (failed[id] or 0) + 1, tally.failed + 1 end
    end)
end
local function AskFor(id)
    local now = GetTime and GetTime() or 0
    if not (C_Item and C_Item.RequestLoadItemDataByID) or (askedFor[id] and now - askedFor[id] < ASK_AGAIN) then return false end
    askedFor[id] = now
    tally.asked = tally.asked + 1
    pcall(C_Item.RequestLoadItemDataByID, id)
    return true
end

-- What an item comes to for this character, by its facts `f`: an entry,
-- nil, a slot's number (gear for it, none better), "wait", or, by facts kept
-- from another visit, "load" (the game has to be asked after all) with the
-- slot and what it would be.
local function Judge(entry, me, gear, plan, all, f)
    local slot, equipLoc, classID, subclassID, stats = SLOT_OF[f.equipLoc], f.equipLoc, f.classID, f.subclassID, f.stats
    local need, goal = Wanted(plan, slot)
    -- Your AI picked it for this goal: it counts, whatever the score says.
    local pick = goal and goal.pickRank and goal.pickRank[tonumber(entry.id)]
    if goal and not pick and (tonumber(f.itemLevel) or 0) < need then goal = nil end
    if not goal and not all then return nil end
    local from = ns.GearLevelFor({ classID = classID, subclassID = subclassID, equipLoc = equipLoc, minLevel = f.minLevel }, me.classFile)
    if not from or from > me.level + (all and AHEAD or 0) then return nil end
    local soon = from > me.level
    if soon then goal, pick = nil, nil end   -- a goal is met only by what you can wear now
    -- A random-stats item ("of the Eagle") seen only by its number has no
    -- stats here: nothing to judge.
    if not stats then waitsFor = "stats" return "wait" end
    if not next(stats) and not pick then return nil end
    local result = ns.GearCompare(f.link, equipLoc, gear, me.classFile, me.spec, stats)
    if not result then waitsFor = "worn" return "wait" end
    -- Item level alone isn't enough: it has to be no worse for your path.
    local fits = result.verdict ~= "worse" and (result.gain or 0) > 0 and not ns.CostsShield(me.spec, equipLoc)
        and ns.FitsPath(stats, ns.WornStats(equipLoc, gear), ns.SpecWeights and ns.SpecWeights(me.spec),
            classID, subclassID, equipLoc, gear[slot])
    if not fits and not pick then return not soon and slot or nil end
    -- To buy without a plan it has to be plainly better, and never half of
    -- what your two-hander does: a one-hander, or something beside it.
    local buy = fits and (result.empty or (result.verdict == "better" and result.gain >= 0.5))
    if buy and (slot == 17 or ONE_HAND[equipLoc]) and TwoHander(gear[16]) then buy = false end
    if not buy and not goal then return not soon and slot or nil end
    local item = {
        id = entry.id, link = f.link, name = f.name, quality = f.quality, icon = f.icon, itemLevel = tonumber(f.itemLevel),
        slot = slot, slotWord = SLOT_WORDS[slot], from = from, soon = soon or nil,
        gain = result.gain or 0, result = result, goal = goal, spec = me.spec, pick = pick, buy = buy or nil,
        key = entry.key or entry.id, sell = tonumber(f.sell),
    }
    if pick then return item end
    if f.old and (me.me or not f.needs) then
        -- Only the game knows what you've trained. Shown meanwhile when it
        -- asks for nothing.
        return "load", slot, f.needs == "" and classID == 4 and item or nil
    end
    if not f.old then f.needs = Needs(f.link) end
    local allowed
    if me.me then allowed = Allowed(f.link, classID == 4 and f.subType or nil, soon)
    elseif f.needs then allowed = AllowedFor(f.needs, me) end
    if allowed == nil then waitsFor = "tooltip" return "wait", slot end
    if not allowed then return nil end
    -- Kept before 1.22.0, without what a vendor pays: asked for once more.
    if f.old and not f.sell then return "load", slot, item end
    return item
end

-- One item for one character. Returns what it comes to (see Judge), whether
-- the server was asked for it, its slot, and what to show while it loads.
local function Look(entry, me, gear, plan, ask, all, counts, turn)
    waitsFor = nil
    local quick = Instant(entry.id, me.classFile)
    if not quick then return nil end
    if not all and quick ~= true and not Wanted(plan, quick) then return nil end   -- not a slot the plan asks for
    local getInfo = C_Item and C_Item.GetItemInfo
    if not getInfo then return nil end
    -- The game says there's no such item: nothing to wait for.
    if (failed[entry.id] or 0) >= 3 then return nil end
    -- Not loaded yet: asked for, and looked up only in turns. Looking an item
    -- up asks the server too, thousands at once every time.
    local missing, asked, meanwhile = false, false, nil
    if C_Item.IsItemDataCachedByID and not arrived[entry.id] then
        local okCached, cached = pcall(C_Item.IsItemDataCachedByID, entry.id)
        missing = okCached and cached == false
    end
    local facts = entry.key and Facts()
    -- By what's kept of it from another visit. True: that settles it.
    local tried, settled, value, slotOf = false, false, nil, nil
    local function Kept()
        if tried then return settled end
        tried = true
        local f = facts and Recall(facts, entry)
        if not (f and SLOT_OF[f.equipLoc]) then return false end
        value, slotOf, meanwhile = Judge(entry, me, gear, plan, all, f)
        settled = value ~= "load"
        return settled
    end
    if missing then
        if Kept() then return value, false, slotOf or quick end
        asked = ask and AskFor(entry.id)
        if turn and not turn() then waitsFor = "item" return "wait", asked, quick, meanwhile end
    end
    local ok, name, link, quality, itemLevel, minLevel, _, subType, _, equipLoc, icon, sell, classID, subclassID = pcall(getInfo, entry.link or entry.ask or entry.id)
    if not (ok and name) then
        if Kept() then return value, asked, slotOf or quick end
        waitsFor = missing and "item" or entry.version and "ending" or "info"
        return "wait", asked or (ask and AskFor(entry.id)), quick, meanwhile
    end
    if not SLOT_OF[equipLoc] or (classID ~= 2 and classID ~= 4) then return nil end
    if entry.version and not entry.link then
        -- The game's answer has to be that very ending.
        if type(link) ~= "string" or ns.VersionKey(entry.id, link) ~= entry.key then
            link = ("|cffffffff|H%s|h[%s]|h|r"):format(entry.ask, name)
        end
    else
        link = entry.link or (type(link) == "string" and link) or ("item:" .. entry.id)
    end
    local f = { name = name, link = link, quality = quality, itemLevel = itemLevel, minLevel = minLevel, subType = subType, equipLoc = equipLoc,
        icon = icon, classID = classID, subclassID = subclassID, stats = ns.ItemStats(link), sell = ns.Usable(sell) and tonumber(sell) or 0 }
    if f.stats and entry.version and counts then
        local which = next(f.stats) and "read" or "blank"
        counts[which] = (counts[which] or 0) + 1
    end
    local slot
    value, slot = Judge(entry, me, gear, plan, all, f)
    -- Not one whose ending the game didn't give, nor one that changes with
    -- your level.
    if facts and f.stats and (next(f.stats) or not entry.version) and quality ~= 7 then Remember(facts, entry.key, f) end
    return value, asked, slot or quick, value == "wait" and meanwhile or nil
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

-- Yours, and another character's: kept apart, so looking for them never
-- stops or replaces your own (SecondOpinion's report reads yours).
--   job: the look under way; cache: the last result; memo: what each item
--   came to, for this plan and gear
local tidied = false
local MINE, THEIRS = { memo = { items = {} } }, { memo = { items = {} } }
-- `all`: what each item came to as well (you may have learned a skill since).
function ns.ForgetUpgrades(all)
    for _, S in ipairs({ MINE, THEIRS }) do
        S.cache = nil
        if all then
            -- What was found stays on show until it's judged again: the game
            -- may have to load it once more, and a good buy went missing for
            -- that long (28 Dec 2026).
            local old, before = S.memo, S.before
            if before and before.stamp == old.stamp then
                for key, item in pairs(before.items) do if old.items[key] == nil then old.items[key] = item end end
            end
            if old.stamp then S.before = old end
            S.memo = { items = {} }
        end
    end
    if ns.ForgetTags then ns.ForgetTags() end
end

local function Me()
    if not (UnitClass and UnitName) then return nil end
    local _, class = UnitClass("player")
    local me = { name = UnitName("player"), classFile = class, level = tonumber(UnitLevel and UnitLevel("player")) or 1, me = true }
    local from
    if ns.MySpec then me.spec, from = ns.MySpec() end
    return me, from
end

-- When prices were last read, by either addon: a new read is a new look.
local function PriceStamp()
    local junk = type(JunkMateDB) == "table" and type(JunkMateDB.auction) == "table" and JunkMateDB.auction[ns.RealmKey()]
    local scan = type(JunkMateScan) == "table" and JunkMateScan or {}
    return table.concat({ tostring(ns.priceVersion or 0), tostring(type(junk) == "table" and junk.lastScan or 0),
        tostring(scan.finished or 0), scan.reading and "reading" or "" }, "/")
end

local function Stamp(me, gear, plan)
    local parts = { tostring(me.key), tostring(me.name), tostring(me.level), tostring(me.spec) }
    for slot = 1, 18 do parts[#parts + 1] = type(gear) == "table" and tostring(gear[slot] or "") or "" end
    for _, goal in ipairs(plan.goals) do
        parts[#parts + 1] = goal.slot .. ":" .. goal.itemLevel .. (goal.met and "+" or goal.loading and "?" or "") .. ":" .. table.concat(goal.picks or {}, ",")
    end
    return table.concat(parts, "|")
end

-- Looks for items that meet your plan's open gear goals. done(result) is
-- called once, maybe straight away. `all`: every slot, for ns.BestBuys too
-- (`found`: all that's better than what you wear; `had`: slots with gear
-- you could wear for sale, better or not). `char`: for that one of your
-- characters (`who` on the result is their key); a look for somebody else
-- drops it unanswered.
function ns.FindUpgrades(done, all, char)
    local me, specFrom = Me()
    if not me then return end
    local S = char and THEIRS or MINE
    local plan, why
    if char then
        me, specFrom, all = { key = char.key, name = char.name, classFile = char.classFile, level = char.level, spec = char.spec }, nil, true
        why = "other"
    else
        plan, why = ns.ActivePlan()
    end
    local base = { plan = plan, goals = plan and plan.goals or {}, list = {}, looked = 0, waiting = 0,
        found = {}, had = {}, waits = {}, all = all, spec = me.spec, specFrom = specFrom, level = me.level, me = me }
    if not plan or why or plan.open == 0 then
        base.noPlan = why or (plan and (plan.loading and "loading" or plan.open == 0 and "all met")) or "no plan"
        -- What you wear is still loading: ask again in a moment.
        if base.noPlan == "loading" then base.waiting = plan.loading end
        if not all then
            if S.cache and not S.cache.all then S.cache = nil end
            done(base)
            return
        end
    end
    plan = plan or EMPTY_PLAN
    local gear = char and (char.gear or {}) or ns.WornGear() or {}
    base.gear, base.who = gear, me.key
    -- What they wear, asked for by name: nothing can be compared before.
    for _, link in pairs(char and gear or {}) do
        local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
        if id and not ns.ItemStats(link) and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    end
    local stamp = Stamp(me, gear, plan)
    local version = PriceStamp()
    local cache = S.cache
    if cache and cache.stamp == stamp and cache.version == version and (cache.all or not all) then done(cache); return end
    -- A look already under way for the same plan, gear and prices: wait for
    -- it rather than stop it (the tab, the background look and SecondOpinion
    -- can all ask at once). A look for something older is stopped, and
    -- whoever waited on it waits on the new one.
    local waiters = { done }
    local job = S.job
    if job then
        if job.stamp == stamp and job.version == version and (job.all or not all) then
            job.waiters[#job.waiters + 1] = done
            return
        end
        if job.key == me.key then
            for _, waiter in ipairs(job.waiters) do waiters[#waiters + 1] = waiter end
        end
        -- Whoever wanted every slot still gets every slot.
        if job.all then all, base.all = true, true end
        job.stop = true
    end
    if S.memo.stamp ~= stamp or (all and not S.memo.all) then S.memo = { stamp = stamp, all = all, items = {}, counts = {} } end
    local known = S.memo
    -- The same prices as the last look (it's only waiting for items): the same list.
    if known.version ~= version then
        known.candidates, known.version = Candidates(), version
        -- Once a session, when it has grown big: what no price is known for
        -- here any more isn't kept (another realm's stays until then).
        if not tidied and #known.candidates > 500 then
            tidied = true
            local here, facts = {}, Facts()
            for _, candidate in ipairs(known.candidates) do here[candidate.key] = true end
            local count = 0
            for _ in pairs(facts) do count = count + 1 end
            if count > 9000 then for key in pairs(facts) do if not here[key] then facts[key] = nil end end end
        end
    end
    local candidates, found = known.candidates, {}
    local since, picks = ns.ListedSince(), {}
    for _, goal in ipairs(plan.goals or {}) do for _, id in ipairs(goal.picks or {}) do picks[id] = true end end
    local this = { all = all, index = 0, waiting = 0, asked = 0, stamp = stamp, version = version, waiters = waiters, key = me.key }
    S.job = this
    -- Whose turn it is to be looked up without being loaded.
    local place, from = 0, known.turn or 0
    local function Turn()
        place = place + 1
        return place > from and place <= from + TURN
    end
    local reasons = {}
    local function Step()
        if this.stop then return end
        local started = Clock()
        while this.index < #candidates do
            this.index = this.index + 1
            local candidate = candidates[this.index]
            local key = candidate.key
            local entry = known.items[key]
            -- Not for sale now, and not your AI's pick: nothing to load it for.
            if entry == nil and not picks[tonumber(candidate.id)] then
                local _, listed = ns.NowPrice(key, since)
                if not listed then entry = false end
            end
            if entry == nil then
                local asked, slot, meanwhile
                refused = nil
                entry, asked, slot, meanwhile = Look(candidate, me, gear, plan, this.asked < MAX_ASK, known.all, known.counts, Turn)
                if entry == "wait" then
                    this.waiting = this.waiting + 1
                    local reason = waitsFor or "other"
                    reasons[reason] = (reasons[reason] or 0) + 1
                    reasons["like " .. reason] = tostring(key)
                    if asked then this.asked = this.asked + 1 end
                    -- Which slot it could be for (true: the game can't say yet).
                    base.waits[slot or true] = true
                    local before = S.before and S.before.stamp == stamp and S.before.items[key]
                    if type(before) == "table" then entry = before
                    elseif meanwhile then entry = meanwhile end
                else
                    known.items[key] = entry or false
                end
                -- Words that ruled something better out, with an example: to
                -- check that none of it is ruled out by mistake.
                if refused then
                    local why = type(ns.db.upgradeRefused) == "table" and ns.db.upgradeRefused or { n = 0 }
                    ns.db.upgradeRefused = why
                    if not why[refused] and why.n < 30 then why.n, why[refused] = why.n + 1, tostring(key) end
                end
                -- An upgrade a moment ago, for the same gear, and not now: kept,
                -- to find out why (a hood came and went, 28 Dec 2026).
                S.good = S.good and S.good.stamp == stamp and S.good or { stamp = stamp, names = {} }
                if type(entry) == "table" then if known.items[key] then S.good.names[key] = entry.name end
                elseif S.good.names[key] then
                    local drops = type(ns.db.upgradeDrops) == "table" and ns.db.upgradeDrops or {}
                    ns.db.upgradeDrops = drops
                    drops[#drops + 1] = { key = key, name = S.good.names[key], came = tostring(entry), why = refused, at = time() }
                    if #drops > 10 then table.remove(drops, 1) end
                    S.good.names[key] = nil
                end
            end
            if type(entry) == "number" and not base.had[entry] then
                local _, listed = ns.NowPrice(key, since)
                if listed then base.had[entry] = true end
            elseif type(entry) == "table" then
                local now, listed, seenNow = ns.NowPrice(key, since)
                local price, priceFrom, _, priceSeen = ns.UsualPrice(entry.id, entry.link)
                -- Only other endings of it seen for sale: said so in the list.
                local other = not price and ns.OtherVersions(entry.id, entry.link) or nil
                price = price or other
                if listed then base.had[entry.slot] = true end
                if price or now then
                    local copy = {}
                    for k, v in pairs(entry) do copy[k] = v end
                    copy.priceOther = other ~= nil
                    copy.usual, copy.priceFrom, copy.priceSeen = price, priceFrom, priceSeen
                    -- What it costs now, while it's for sale.
                    copy.price, copy.listed, copy.seenNow = listed and now or price or now, listed, seenNow
                    -- The goal as the plan has it now (its words can change).
                    local _, goal = Wanted(plan, copy.slot)
                    copy.goal = copy.goal and (goal or copy.goal)
                    found[#found + 1] = copy
                end
            end
            if this.index % 5 == 0 and Clock() - started > BUDGET_MS then break end
        end
        if this.index < #candidates and C_Timer and C_Timer.After then
            C_Timer.After(0, function() ns.Try("FindUpgrades", Step) end)
            return
        end
        if S.job == this then S.job = nil end
        known.turn = from + TURN < place and from + TURN or 0
        do
            -- The last forty looks: how many wait, and for what.
            local log = type(ns.db.upgradeLoad) == "table" and ns.db.upgradeLoad or {}
            ns.db.upgradeLoad = log
            log[#log + 1] = { at = time(), who = char and "other" or "me", all = all and true or false, waiting = this.waiting, of = #candidates, why = reasons,
                asked = tally.asked, came = tally.came, failed = tally.failed }
            while #log > 40 do table.remove(log, 1) end
        end
        -- For the plan: what meets a goal and is for sale (your AI's picks
        -- always), and for ns.BestBuys everything that's better.
        local meets = {}
        for _, item in ipairs(found) do
            if item.goal and (item.listed or item.pick) then meets[#meets + 1] = item end
        end
        base.found, base.since = found, since
        if all and not char and type(ns.db.upgradeCheck) ~= "string" then
            -- Whether the game gives a random ending's stats when asked.
            ns.db.upgradeCheck = { when = time(), looked = #candidates, waiting = this.waiting,
                read = known.counts.read or 0, blank = known.counts.blank or 0 }
        end
        base.list, base.looked, base.waiting, base.stamp, base.version = Finish(meets), #candidates, this.waiting + (plan.loading or 0), stamp, version
        -- For SecondOpinion's report: the best several for each goal (found
        -- is sorted now), so your AI can choose among them.
        local choices, per = {}, {}
        for _, item in ipairs(meets) do
            per[item.slot] = (per[item.slot] or 0) + 1
            if per[item.slot] <= CHOICES_PER_SLOT or item.pick then choices[#choices + 1] = item end
        end
        base.choices, base.when = choices, date and date("%Y-%m-%d %H:%M") or nil
        S.cache = base
        if ns.ForgetTags then ns.ForgetTags() end
        for _, waiter in ipairs(this.waiters) do ns.Try("FindUpgrades done", waiter, base) end
    end
    Step()
end

function ns.UpgradesBusy() return MINE.job ~= nil or THEIRS.job ~= nil end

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
        local entry = me and Look({ id = itemID }, me, ns.WornGear() or {}, plan, false)
        if type(entry) == "table" and entry.goal then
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
    local function Ready() local cache = MINE.cache return cache and cache.choices and not cache.noPlan end
    if not Ready() then
        if not MINE.job then pcall(ns.FindUpgrades, function() end) end
        if not Ready() then return nil end
    end
    local result = MINE.cache
    -- Items still loading: look again (only at those) for next time.
    local now = GetTime and GetTime() or 0
    if (result.waiting or 0) > 0 and not MINE.job and now - lastSettle > 5 then
        lastSettle = now
        MINE.cache = nil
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
                price = item.usual or item.price, change = ok and Plain(change) or "", pick = item.pick }
        end
    end
    return out
end

-- After login, while your plan has open gear goals: keep looking, a few
-- seconds apart, until the items the game was still loading are in, so
-- SecondOpinion's report (and the Upgrades tab) has the full list.
local function Settle(pass)
    if pass > 20 or MINE.job then return end
    ns.FindUpgrades(function(result)
        if (result.waiting or 0) > 0 and (not result.noPlan or result.noPlan == "loading") and C_Timer and C_Timer.After then
            C_Timer.After(5, function()
                if MINE.cache == result then MINE.cache = nil end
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

----------------------------------------------------------------------------
-- The best buy for each slot
----------------------------------------------------------------------------

-- The most to spend on one item, step by step: these while you have more,
-- then all you have, then any price. Kept per character: a number, "any",
-- or nil for all you have.
local STEPS = { 1000, 2500, 5000, 10000, 20000, 50000, 100000, 200000, 500000, 1000000, 2000000, 5000000, 10000000 }
local function Mine()
    local guid = UnitGUID and UnitGUID("player")
    return ns.Usable(guid) and type(guid) == "string" and guid or "?"
end
local function Purse()
    local money = GetMoney and GetMoney()
    return ns.Usable(money) and tonumber(money) or 0
end
-- The limit now: copper (nil: any price), and "all", "any" or "set".
function ns.UpgradeMax()
    local kept = type(ns.db.upgradeMax) == "table" and ns.db.upgradeMax[Mine()] or nil
    if kept == "any" then return nil, "any" end
    local purse = Purse()
    if type(kept) == "number" and kept < purse then return kept, "set" end
    return purse, "all"
end
-- One step up (1) or down (-1); false at the end.
function ns.StepUpgradeMax(by)
    local purse, options = Purse(), {}
    for _, amount in ipairs(STEPS) do if amount < purse then options[#options + 1] = amount end end
    options[#options + 1] = "all"
    options[#options + 1] = "any"
    local max, kind = ns.UpgradeMax()
    local at = kind == "any" and #options or #options - 1
    if kind == "set" then
        for index, amount in ipairs(options) do if type(amount) == "number" and amount <= max then at = index end end
    end
    local to = options[at + by]
    if not to then return false end
    ns.db.upgradeMax = type(ns.db.upgradeMax) == "table" and ns.db.upgradeMax or {}
    ns.db.upgradeMax[Mine()] = to ~= "all" and to or nil
    return true
end
-- "value" (the cheapest that's nearly as good as the best) or "biggest".
function ns.UpgradeMode(set)
    if set then ns.db.upgradeMode = set end
    return ns.db.upgradeMode == "biggest" and "biggest" or "value"
end

-- What in your bags beats what you wear: { [slot] = entry }. For another
-- character: only what can still be mailed to them.
function ns.BagUpgrades(result)
    local best, me = {}, result.me
    if not (me and C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemLink) then return best end
    local gear = result.who and result.gear or ns.WornGear() or {}
    local function CanGo(bag, index)
        if not result.who then return true end
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, index)
        return ok and type(info) == "table" and ns.Usable(info.isBound) and info.isBound == false
    end
    for bag = 0, 4 do
        local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
        for index = 1, ok and tonumber(slots) or 0 do
            local okLink, link = pcall(C_Container.GetContainerItemLink, bag, index)
            local id = okLink and ns.Usable(link) and type(link) == "string" and tonumber(link:match("item:(%d+)"))
            local entry = id and Look({ id = id, link = link }, me, gear, EMPTY_PLAN, false, true)
            if type(entry) == "table" and entry.buy and not entry.soon and CanGo(bag, index)
                    and not (best[entry.slot] and best[entry.slot].gain >= entry.gain) then best[entry.slot] = entry end
        end
    end
    return best
end

-- What an item costs in the end: its price, less what a vendor pays for it
-- once you've outgrown it (you can't sell worn gear to players). Nil when
-- it isn't for sale now, or a vendor pays nothing or that isn't known.
function ns.RealCost(item)
    local sell = item and tonumber(item.sell) or 0
    if sell <= 0 or not (item.listed and item.price) or item.priceOther then return nil end
    return item.price - sell, sell
end
local function Cost(item) return ns.RealCost(item) or item.price end

-- One answer for every slot, in order: { slot, word, state, item, top }.
--   "buy"      item: what to buy; top: a bigger upgrade that costs more
--   "bag"      item: as good or better, in your bags already
--   "got"      item: a gift, bought for them already (another character)
--   "over"     item: the cheapest upgrade, over what you want to spend
--   "level"    item: the first you grow into; dear: over what you'd spend
--   "hands"    your two-hander uses this hand as well
--   "above"    the two-hander chosen for the main hand does
--   "wait"     still looking
--   "nothing"  gear for sale, none better;  "none": none for sale at all
-- result: from ns.FindUpgrades(done, true); `settled` on it: the rest
-- won't load, say what's known. max: copper, nil for any price.
function ns.BestBuys(result, max, mode, bags)
    local by, rows = {}, {}
    for _, item in ipairs(result.found or {}) do
        if item.buy and item.listed and item.price then
            by[item.slot] = by[item.slot] or {}
            table.insert(by[item.slot], item)
        end
    end
    for _, slot in ipairs(ns.SLOT_ORDER) do
        if Group(slot) == slot then
            local word = slot == 11 and "Ring" or slot == 13 and "Trinket" or SLOT_WORDS[slot]
            local row = { slot = slot, word = word }
            local best, over, level
            for _, item in ipairs(by[slot] or {}) do
                local within = not max or item.price <= max
                if item.soon then
                    -- Within the limit first, then the soonest, then the best.
                    local was = level and (not max or level.price <= max)
                    if not level or (within and not was) or (within == was and (item.from < level.from
                        or (item.from == level.from and item.gain > level.gain))) then level = item end
                elseif not within then
                    if not over or item.price < over.price or (item.price == over.price and item.gain > over.gain) then over = item end
                elseif not best or item.gain > best.gain or (item.gain == best.gain and Cost(item) < Cost(best)) then
                    best = item
                end
            end
            local choice = best
            if best and mode ~= "biggest" then
                for _, item in ipairs(by[slot]) do
                    -- (what you'd have to pay now is within your limit)
                    if not item.soon and (not max or item.price <= max) and Cost(item) < Cost(choice) and item.gain >= best.gain * NEARLY then choice = item end
                end
            end
            local bag = bags and bags[slot]
            local gift = result.who and ns.GiftFor(result.who, slot)
            local main = slot == 17 and rows[1] and rows[1].slot == 16 and rows[1] or nil
            local twoHands = main and (main.state == "buy" or main.state == "bag" or main.state == "got") and TwoHander(main.item.link)
                and not TwoHander((result.gear or ns.WornGear() or {})[16])
            if gift then row.state, row.item = "got", gift
            elseif twoHands then row.state = "above"
            elseif bag and (not choice or bag.gain >= choice.gain) then row.state, row.item = "bag", bag
            elseif choice then row.state, row.item, row.top = "buy", choice, choice ~= best and best or nil
            -- One they can wear within three levels, for what you'd pay, before
            -- one that's over it.
            elseif level and (not max or level.price <= max) and level.from <= (result.level or 0) + 3 then row.state, row.item = "level", level
            elseif over then row.state, row.item = "over", over
            elseif level then row.state, row.item, row.dear = "level", level, max ~= nil and level.price > max
            elseif slot == 17 and TwoHander((result.gear or ns.WornGear() or {})[16]) then row.state = "hands"
            elseif not result.settled and result.waits and (result.waits[slot] or result.waits[true]) then row.state = "wait"
            else row.state = (result.had or {})[slot] and "nothing" or "none" end
            rows[#rows + 1] = row
        end
    end
    return rows
end

----------------------------------------------------------------------------
-- Gifts: bought (or set aside) for another of your characters
----------------------------------------------------------------------------

-- db.gifts = { { to = their key, toName, id, name, link, icon, quality,
-- slot, at, sent } }. Kept until they have it, or a month. MailMate offers
-- the ones in your bags on Quick send (AuctionMate_ForMail).
local MONTH = 30 * 86400
local function Gifts()
    local kept = {}
    for _, gift in ipairs(type(ns.db.gifts) == "table" and ns.db.gifts or {}) do
        if type(gift) == "table" and type(gift.to) == "string" and tonumber(gift.id) and time() - (tonumber(gift.at) or 0) < MONTH then kept[#kept + 1] = gift end
    end
    ns.db.gifts = kept
    return kept
end

function ns.AddGift(char, item)
    local list = Gifts()
    local name = type(item.link) == "string" and item.link:match("%[(.-)%]") or item.name
    list[#list + 1] = { to = char.key, toName = char.name, id = tonumber(item.id), name = name, link = item.link, icon = item.icon,
        quality = item.quality, slot = item.slot, at = time() }
    return list[#list]
end
function ns.GiftFor(key, slot)
    for _, gift in ipairs(Gifts()) do if gift.to == key and gift.slot == slot then return gift end end
end
function ns.DropGift(gift)
    local list = Gifts()
    for index = #list, 1, -1 do if list[index] == gift then table.remove(list, index) end end
end

-- Where it is: "sent", "bags" (yours: ready to mail), or "bought" (waiting
-- in your own mail).
function ns.GiftState(gift)
    if gift.sent then return "sent" end
    local ok, count = pcall(function() return C_Item.GetItemCount(gift.id) end)
    return ok and ns.Usable(count) and (tonumber(count) or 0) > 0 and "bags" or "bought"
end

-- You're on that character now, and they have it: done.
function ns.GotGifts(guid)
    local list = Gifts()
    local worn = ns.WornGear() or {}
    for index = #list, 1, -1 do
        local gift = list[index]
        if gift.to == guid then
            local has = ns.GiftState({ id = gift.id }) == "bags"
            for _, link in pairs(worn) do if type(link) == "string" and link:find("item:" .. gift.id .. ":", 1, true) then has = true end end
            if has then table.remove(list, index) end
        end
    end
end

-- For MailMate: what's still to be mailed, { to = key, toName, id, name }.
function AuctionMate_ForMail()
    local out = {}
    local me = UnitGUID and UnitGUID("player")
    if not ns.db then return out end
    for _, gift in ipairs(Gifts()) do
        if not gift.sent and gift.to ~= me then out[#out + 1] = { to = gift.to, toName = gift.toName, id = gift.id, name = gift.name } end
    end
    return out
end

-- A mail went to one of them with it on, from any mail window.
do
    local going
    local function Named(to, name)
        to, name = tostring(to or ""):lower(), tostring(name or ""):lower()
        return name ~= "" and (to == name or to:sub(1, #name + 1) == name .. " " or to:sub(1, #name + 1) == name .. "-")
    end
    if hooksecurefunc and type(SendMail) == "function" then
        hooksecurefunc("SendMail", function(to)
            going = {}
            if not ns.db or not GetSendMailItem then return end
            local on = {}
            for slot = 1, 12 do
                local ok, name, id = pcall(GetSendMailItem, slot)
                if ok and ns.Usable(id) and id then on[#on + 1] = { id = id, name = name } end
            end
            for _, gift in ipairs(Gifts()) do
                if not gift.sent and Named(to, gift.toName) then
                    for index, item in ipairs(on) do
                        if item.id == gift.id and (not gift.name or item.name == gift.name) then
                            going[#going + 1] = gift
                            table.remove(on, index)
                            break
                        end
                    end
                end
            end
        end)
    end
    local mail = CreateFrame("Frame")
    for _, event in ipairs({ "MAIL_SEND_SUCCESS", "MAIL_FAILED", "MAIL_SHOW", "MAIL_CLOSED" }) do pcall(mail.RegisterEvent, mail, event) end
    local told = {}
    mail:SetScript("OnEvent", function(_, event)
        if not ns.db then return end
        if event == "MAIL_SHOW" then
            -- MailMate shows them itself; without it, a line in chat, once.
            if type(MailMateDB) == "table" then return end
            for _, gift in ipairs(Gifts()) do
                if not told[gift] and gift.to ~= (UnitGUID and UnitGUID("player")) and ns.GiftState(gift) == "bags" then
                    told[gift] = true
                    ns.Print(("%s is for %s: mail it to them."):format(gift.name or "Something you bought", gift.toName or "another character"))
                end
            end
            return
        end
        if event == "MAIL_SEND_SUCCESS" then for _, gift in ipairs(going or {}) do gift.sent = time() end end
        going = nil
    end)
    ns.giftMail = mail   -- for the tests
end
