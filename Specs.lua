local addonName, ns = ...

-- The way each of your characters is going (the talent build TalentMate
-- follows, else the tree with the most points) and what that wants from
-- gear: the stat priority in Wowhead's WoW Forever guide for the spec.
-- The same lists and weights as SecondOpinion's crafted upgrades
-- (SecondOpinion/BuildCheck.lua), so both addons judge gear alike.

-- Wowhead, WoW Forever stat priority guides (read 2026-12-06), best first.
-- https://www.wowhead.com/forever/guide/classes/<class>/<spec>/stat-priority-pve-<dps|tank|healer>
ns.STAT_PRIORITY = {
    ["DRUID/balance"] = { "Spell Penetration", "Hit Chance until 17%", "Critical Strike Chance", "Haste", "Spell Damage", "Arcane Damage", "Nature Damage", "Intellect", "Spirit", "Stamina" },
    ["DRUID/feral"] = { "Critical Strike Chance", "Hit Chance (8% cap)", "Reduced Dodge/Parry Chance (6.5% cap)", "Haste", "Weapon DPS", "Agility = Strength", "Attack Power", "Intellect", "Spirit", "Stamina" },
    ["DRUID/restoration"] = { "Spell Healing", "Critical Strike Chance", "Spell Haste", "Spirit", "Intellect", "MP5", "Stamina" },
    ["HUNTER/beast-mastery"] = { "Hit Chance until 8%", "Critical Strike Chance", "Haste", "Agility", "Intellect", "(Ranged) Attack Power", "Spirit", "Stamina" },
    ["HUNTER/marksmanship"] = { "Hit Chance until 8%", "Critical Strike Chance", "Haste", "Agility", "Intellect", "(Ranged) Attack Power", "Spirit", "Stamina" },
    ["HUNTER/survival"] = { "Hit Chance", "Critical Strike Chance", "Haste", "Agility", "Intellect", "Strength", "Attack Power", "Spirit", "Stamina" },
    ["MAGE/arcane"] = { "Hit Chance until 17%", "Spell Damage", "Critical Strike Chance", "Haste", "Spell Piercing", "Intellect", "Spirit", "Stamina" },
    ["MAGE/fire"] = { "Hit Chance until 17%", "Spell Damage (+ Fire Damage)", "Critical Strike Chance", "Haste", "Spell Piercing", "Intellect", "Spirit", "Stamina" },
    ["MAGE/frost"] = { "Hit Chance until 11-12%", "Critical Strike Chance", "Spell Damage (+Frost and Arcane Damage)", "Intellect", "Spirit", "Stamina" },
    ["PALADIN/holy"] = { "Healing Power", "Intellect", "Critical Strike", "Spirit" },
    ["PALADIN/protection"] = { "Stamina", "Defense until 440", "Armor", "Agility", "Block Chance", "Spell Power", "Parry", "Dodge", "Strength", "Hit (8%)", "Expertise (6.5%)", "Crit", "Haste", "Intellect" },
    ["PALADIN/retribution"] = { "Hit Chance (1%)", "Expertise (1%)", "Critical Strike (1%)", "Haste (1%)", "Weapon Skill (+1)", "Weapon DPS (+1)", "Strength", "Spell Damage", "Agility", "Intellect", "Attack Power", "Spell Piercing", "Stamina" },
    ["PRIEST/discipline"] = { "Healing Power", "Intellect", "Spirit", "Critical Strike Chance", "Spell Damage", "Stamina" },
    ["PRIEST/shadow"] = { "Hit Chance until 17%", "Spell Critical Strike Chance", "Spell Damage (Shadow Damage)", "Intellect", "Spirit", "Stamina" },
    ["ROGUE/assassination"] = { "Hit Chance until 8%", "Expertise to 6.5%", "Weapon skill to 308", "Hit to 17% (Poison cap)", "Agility", "Critical Strike Chance", "Haste Rating", "Strength", "Attack Power", "Stamina" },
    ["ROGUE/combat"] = { "Hit Chance until 8%", "Expertise to 6.5%", "Weapon skill to 308", "Hit to 17% (Poison cap)", "Agility", "Critical Strike Chance", "Haste Rating", "Strength", "Attack Power", "Stamina" },
    ["ROGUE/subtlety"] = { "Hit Chance until 8%", "Expertise to 6.5%", "Weapon skill to 308", "Hit to 17% (Poison cap)", "Agility", "Critical Strike Chance", "Haste Rating", "Strength", "Attack Power", "Stamina" },
    ["SHAMAN/elemental"] = { "Haste / Cast Speed", "Hit Chance until 17%", "Critical Strike Chance", "Spell Piercing", "Spell Damage", "Nature Damage / Fire Damage", "Intellect", "Spirit", "Strength (only while leveling)", "Stamina" },
    ["SHAMAN/enhancement"] = { "Hit Chance to minimum 8%", "Expertise to 6.5%", "Critical Strike Chance", "Haste", "Intellect", "Strength", "Spell Damage", "Spell Piercing", "Agility", "Attack Power", "Spirit", "Stamina" },
    ["SHAMAN/restoration"] = { "Spell Healing", "Critical Strike Chance", "Haste / Cast Speed", "Intellect", "Spirit", "MP5", "Spell Damage (only while leveling)", "Hit Chance until 17% (only while leveling)", "Spell Piercing (only while leveling)", "Strength (only while leveling)", "Stamina" },
    ["WARLOCK/affliction"] = { "Spell Power / + Shadow Damage", "Crit Chance", "Hit Chance (up to 12% from gear)", "Haste", "Intellect", "Spell Pierce", "Spirit" },
    ["WARLOCK/demonology"] = { "Spell Power / + Fire or Shadow Damage", "Hit Chance (17% from gear)", "Crit Chance", "Haste", "Spell Pierce", "Intellect", "Spirit" },
    ["WARLOCK/destruction"] = { "Spell Power / + Fire Damage", "Hit Chance (up to 12% from gear)", "Crit Chance", "Haste", "Spell Pierce", "Intellect", "Spirit" },
    ["WARRIOR/arms"] = { "Hit Chance until 8%", "Expertise until 6.5%", "Critical Strike Chance", "Strength", "Agility", "Haste", "Hit Chance after 8%" },
    ["WARRIOR/fury"] = { "Weapon Skill until 305", "Hit Chance until 9%", "Expertise", "Critical Strike Chance", "Strength", "Agility", "Stamina" },
    ["WARRIOR/protection"] = { "Stamina", "Defense until 440", "Armor", "Agility", "Parry", "Dodge", "Block Value", "Expertise (6.5%)", "Block Chance", "Attack Power/Strength", "Hit (8%)", "Crit", "Haste" },
}
-- Wowhead has no Holy Priest stat page: Discipline's, the other healer.
ns.STAT_PRIORITY["PRIEST/holy"] = ns.STAT_PRIORITY["PRIEST/discipline"]
local TREES = {
    DRUID = { balance = "balance", ["feral combat"] = "feral", feral = "feral", restoration = "restoration" },
    HUNTER = { ["beast mastery"] = "beast-mastery", marksmanship = "marksmanship", survival = "survival" },
    MAGE = { arcane = "arcane", fire = "fire", frost = "frost" },
    PALADIN = { holy = "holy", protection = "protection", retribution = "retribution" },
    PRIEST = { discipline = "discipline", holy = "holy", shadow = "shadow" },
    ROGUE = { assassination = "assassination", combat = "combat", subtlety = "subtlety" },
    SHAMAN = { elemental = "elemental", enhancement = "enhancement", restoration = "restoration" },
    WARLOCK = { affliction = "affliction", demonology = "demonology", destruction = "destruction" },
    WARRIOR = { arms = "arms", fury = "fury", protection = "protection" },
}
-- Before any talents: the usual leveling spec.
local DEFAULT_SPEC = { DRUID = "feral", HUNTER = "beast-mastery", MAGE = "frost", PALADIN = "retribution", PRIEST = "shadow",
    ROGUE = "combat", SHAMAN = "enhancement", WARLOCK = "affliction", WARRIOR = "arms" }

-- What one point of each kind of stat is roughly worth, before the spec's
-- order: a percent of crit is worth far more than a point of Intellect.
local PER_POINT = { hit = 10, crit = 10, haste = 10, expertise = 8, spellpen = 0.5, spell = 1, heal = 0.6, ap = 0.4,
    str = 1, agi = 1, sta = 1, int = 1, spi = 1, armor = 0.02, defense = 1, block = 5, blockvalue = 0.5, parry = 10, dodge = 10,
    mp5 = 2, dps = 3 }
local PHRASES = {   -- the guide's words to a kind, checked in this order
    { "reduced dodge", "expertise" }, { "expertise", "expertise" }, { "weapon skill", nil }, { "weapon dps", "dps" },
    { "crit", "crit" }, { "hit", "hit" }, { "haste", "haste" }, { "cast speed", "haste" },
    { "pierc", "spellpen" }, { "penetration", "spellpen" }, { "heal", "heal" },
    { "spell power", "spell" }, { "spell damage", "spell" }, { "shadow damage", "spell" }, { "fire damage", "spell" },
    { "arcane damage", "spell" }, { "nature damage", "spell" }, { "frost damage", "spell" },
    { "attack power", "ap" }, { "defense", "defense" }, { "armor", "armor" }, { "block value", "blockvalue" },
    { "block", "block" }, { "parry", "parry" }, { "dodge", "dodge" }, { "mp5", "mp5" },
    { "intellect", "int" }, { "spirit", "spi" }, { "stamina", "sta" }, { "strength", "str" }, { "agility", "agi" },
}
-- Specs whose damage comes from their weapon, whether or not the guide
-- names weapon damage.
local PHYSICAL = { HUNTER = true, ROGUE = true, WARRIOR = true, ["DRUID/feral"] = true, ["PALADIN/retribution"] = true,
    ["PALADIN/protection"] = true, ["SHAMAN/enhancement"] = true }

-- Damage of one school ("Frost Damage") only helps the spells of that
-- school: the ones the spec's guide names, else the ones its class casts.
local SCHOOLS = { "holy", "fire", "nature", "frost", "shadow", "arcane" }
local USES = {
    ["DRUID/balance"] = { "arcane", "nature" },
    ["MAGE/arcane"] = { "arcane" }, ["MAGE/fire"] = { "fire" }, ["MAGE/frost"] = { "frost", "arcane" },
    PALADIN = { "holy" }, ["PRIEST/shadow"] = { "shadow" }, PRIEST = { "holy", "shadow" },
    SHAMAN = { "nature", "fire" },
    ["WARLOCK/affliction"] = { "shadow" }, ["WARLOCK/demonology"] = { "fire", "shadow" }, ["WARLOCK/destruction"] = { "fire" },
}
local function School(key)
    -- By the stat's own name, else by the game's words for it.
    for _, text in ipairs({ tostring(key), type(_G[key]) == "string" and _G[key] or "" }) do
        for _, school in ipairs(SCHOOLS) do
            if text:upper():find(school:upper(), 1, true) then return school end
        end
    end
end

-- How much each kind of stat counts for a spec: { kind = weight }, best 1.
function ns.StatWeights(key)
    local list = ns.STAT_PRIORITY[key]
    if not list then return nil end
    local weights, n = {}, #list
    for rank, words in ipairs(list) do
        local lower = words:lower()
        local found = {}
        for _, phrase in ipairs(PHRASES) do
            local at = lower:find(phrase[1], 1, true)
            if at and phrase[2] and not found[phrase[2]] then
                -- "Agility = Strength": both at this rank. "Hit Chance after
                -- 8%" doesn't lower hit already ranked.
                found[phrase[2]] = true
                if not weights[phrase[2]] then weights[phrase[2]] = (n - rank + 1) / n end
                if phrase[2] == "dodge" and lower:find("reduced", 1, true) then weights.dodge = nil end
            end
        end
    end
    local class = key:match("^(%u+)/")
    if (PHYSICAL[class] or PHYSICAL[key]) and not weights.dps then weights.dps = 0.9 end
    -- Strength counts for the Attack Power it gives, so Attack Power does
    -- too (the warrior guides only name Strength).
    if (PHYSICAL[class] or PHYSICAL[key]) and not weights.ap then weights.ap = weights.str end
    weights.sta = weights.sta or 0.1   -- staying alive while leveling
    weights.armor = weights.armor or 0.1
    for _, school in ipairs(USES[key] or USES[class] or {}) do weights[school] = weights.spell end
    return weights
end

-- An item stat's key (ITEM_MOD_..._SHORT and such) to a kind, or nil.
local function Kind(key)
    key = tostring(key):upper()
    if key:find("DAMAGE_PER_SECOND", 1, true) then return "dps" end
    if key == "RESISTANCE0_NAME" then return "armor" end
    if key:find("RESISTANCE", 1, true) then return nil end
    if key:find("CRIT", 1, true) then return "crit" end
    if key:find("HIT", 1, true) then return "hit" end
    if key:find("HASTE", 1, true) then return "haste" end
    if key:find("EXPERTISE", 1, true) then return "expertise" end
    if key:find("PENETRATION", 1, true) then return "spellpen" end
    if key:find("HEALTH", 1, true) then return nil end
    if key:find("HEAL", 1, true) then return "heal" end
    if key:find("SPELL_POWER", 1, true) or key:find("SPELL_DAMAGE", 1, true) or key:find("_DAMAGE_DONE", 1, true) then return School(key) or "spell" end
    if key:find("ATTACK_POWER", 1, true) then return "ap" end
    if key:find("DEFENSE", 1, true) then return "defense" end
    if key:find("BLOCK_VALUE", 1, true) then return "blockvalue" end
    if key:find("BLOCK", 1, true) then return "block" end
    if key:find("PARRY", 1, true) then return "parry" end
    if key:find("DODGE", 1, true) then return "dodge" end
    if key:find("REGEN", 1, true) or key:find("MANA_REGENERATION", 1, true) then return "mp5" end
    if key:find("STRENGTH", 1, true) then return "str" end
    if key:find("AGILITY", 1, true) then return "agi" end
    if key:find("STAMINA", 1, true) then return "sta" end
    if key:find("INTELLECT", 1, true) then return "int" end
    if key:find("SPIRIT", 1, true) then return "spi" end
end

function ns.GearScore(stats, weights)
    local score = 0
    for key, value in pairs(stats or {}) do
        local kind = Kind(key)
        if kind and weights[kind] then
            local v = tonumber(value) or 0
            if kind == "spell" and weights.heal and not weights.spell and tostring(key):upper():find("SPELL_POWER", 1, true) then
                kind = "heal"
            end
            score = score + v * (PER_POINT[kind] or 1) * (weights[kind] or 0)
        end
    end
    return score
end

-- Kinds of stat by item stat key, for GearCompare.
ns.StatKind = Kind
ns.PER_POINT = PER_POINT
ns.SCHOOL = {}
for _, school in ipairs(SCHOOLS) do ns.SCHOOL[school] = true end

-- What each kind of stat does, for "What to look for": from the game's own
-- words on the character page (WoW Forever, read 2026-12-28).
local WORDS = { hit = "Hit chance", crit = "Critical Strike", haste = "Haste", expertise = "Expertise", spellpen = "Spell Piercing",
    spell = "Spell Damage", heal = "Healing", ap = "Attack Power", str = "Strength", agi = "Agility", sta = "Stamina",
    int = "Intellect", spi = "Spirit", armor = "Armor", defense = "Defense", block = "Block chance", blockvalue = "Block Value",
    parry = "Parry", dodge = "Dodge", mp5 = "Mana every 5 seconds", dps = "Weapon damage" }
local HEALERS = { ["DRUID/restoration"] = true, ["PALADIN/holy"] = true, ["PRIEST/discipline"] = true, ["PRIEST/holy"] = true,
    ["SHAMAN/restoration"] = true }
local BLOCKERS = { WARRIOR = true, PALADIN = true, SHAMAN = true }

local function Does(kind, key)
    local class = key:match("^(%u+)/")
    local weapon, healer = PHYSICAL[class] or PHYSICAL[key], HEALERS[key]
    -- Weapon users who cast too.
    local both = weapon and (class == "PALADIN" or class == "SHAMAN")
    if kind == "hit" then return weapon and "fewer attacks miss" or "fewer spells miss" end
    if kind == "crit" then return healer and "big heals more often" or "big hits more often" end
    if kind == "haste" then return both and "faster attacks and casting" or weapon and "faster attacks" or "faster casting" end
    if kind == "expertise" then return "enemies dodge and parry less" end
    if kind == "dps" then return "harder swings and shots" end
    if kind == "ap" then return "more weapon damage" end
    if kind == "str" then return BLOCKERS[class] and "more weapon damage; a shield blocks more" or "more weapon damage" end
    if kind == "agi" then
        if class == "HUNTER" or class == "ROGUE" then return "more damage, crits, armor and dodge" end
        if key == "DRUID/feral" then return "more crits, armor and dodge; damage as a cat" end
        return "more crits, armor and dodge"
    end
    if kind == "int" then return "more mana and spell crits" end
    if kind == "spi" then return "health and mana back faster between fights" end
    if kind == "sta" then return "more health" end
    if kind == "armor" then return "less damage from weapons" end
    if kind == "mp5" then return "some mana back every 5 seconds" end
    if kind == "heal" then return "bigger heals" end
    if kind == "spellpen" then return "enemies resist spells less" end
    if kind == "defense" then return "harder to hit and crit" end
    if kind == "block" then return "a shield blocks more often" end
    if kind == "blockvalue" then return "each block stops more" end
    if kind == "parry" or kind == "dodge" then return "avoids more attacks" end
    if kind == "spell" then
        local schools = {}
        for _, school in ipairs(USES[key] or USES[class] or {}) do schools[#schools + 1] = school:sub(1, 1):upper() .. school:sub(2) end
        return "stronger spells" .. (#schools > 0 and " (" .. table.concat(schools, ", ") .. " too)" or "")
    end
end

-- The same in a word or two, for beside a number ("+4 Intellect (mana,
-- crits)"); nil when the stat's own name says it.
local BRIEF = { expertise = "fewer dodged", ap = "damage", str = "damage", int = "mana, crits", spi = "recovery",
    sta = "health", armor = "protection", defense = "protection", spellpen = "fewer resists" }
local function Brief(kind, key)
    if kind == "agi" then return (key:find("^HUNTER") or key:find("^ROGUE")) and "damage, crits" or "crits, dodge" end
    return BRIEF[kind or ""]
end

-- What a piece of gear gives and takes for a spec, as two plain lines:
-- "+4 Intellect (mana, crits)" and "2 Stamina (health)". The most
-- important first, three at most; nil for a side with nothing.
function ns.GainLoss(result, key)
    local sides = { [true] = {}, [false] = {} }
    for _, stat in ipairs(result and result.stats or {}) do
        local brief = type(key) == "string" and Brief(stat.kind, key)
        local text = stat.up and stat.text or stat.text:gsub("^%-", "")
        if stat.text == "no shield" then text = "the shield" end
        table.insert(sides[stat.up and true or false], text .. (brief and (" (" .. brief .. ")") or ""))
    end
    local function Join(list)
        if #list == 0 then return nil end
        local text = table.concat(list, ", ", 1, math.min(3, #list))
        return #list > 3 and ("%s and %d more"):format(text, #list - 3) or text
    end
    return Join(sides[true]), Join(sides[false])
end

-- How much is enough, from the guide's words: "8%", "440"; and whether
-- it's only for leveling. "Hit Chance (1%)" is the guide's unit, not a cap.
local function Enough(words)
    local lower = words:lower()
    local at = lower:match("until ([%d%.%-]+%%?)") or lower:match("minimum ([%d%.]+%%?)") or lower:match("to ([%d%.]+%%?)")
        or lower:match("%(([%d%.]+%%)")
    if at == "1%" then at = nil end
    return at, lower:find("while leveling", 1, true) ~= nil
end

-- How much hit, expertise and defense this character has now, worked out
-- as the game's own character page does (Forever's PaperDollFrameStats).
-- Talents are in it: Precision 3/3 and no hit on any gear reads 3% (seen in
-- SecondOpinion's saved data, 2026-12-28). { hit, expertise, defense };
-- what the game won't say is left out.
function ns.StatsNow(key)
    if type(key) ~= "string" then return nil end
    local class = key:match("^(%u+)/")
    local function Number(fn, ...)
        if type(fn) ~= "function" then return nil end
        local ok, value, more = pcall(fn, ...)
        if not ok or not ns.Usable(value) or type(value) ~= "number" then return nil end
        return value, ns.Usable(more) and tonumber(more) or 0
    end
    local out = {}
    local rating, plus
    if class == "HUNTER" then
        rating, plus = Number(GetCombatRatingBonus, CR_HIT_RANGED or 7), Number(GetRangedHitModifier)
    elseif PHYSICAL[class] or PHYSICAL[key] then
        rating, plus = Number(GetCombatRatingBonus, CR_HIT_MELEE or 6), Number(GetHitModifier)
    else
        rating, plus = Number(GetCombatRatingBonus, CR_HIT_SPELL or 8), Number(GetSpellHitModifier)
    end
    if plus then out.hit = plus + (rating or 0) end
    out.expertise = Number(GetExpertise)
    local base, extra = Number(UnitDefenseSkill, "player")
    if base then out.defense = math.max(0, base + extra) end
    return next(out) and out or nil
end

local function Plain(value, percent)
    local text = ("%.1f"):format(value):gsub("%.0$", "")
    return text .. (percent and "%" or "")
end
-- How far along a stat with a goal is: "3% of 8%", "8%, enough", and
-- whether it's enough. The guide's "12% from gear" can't be held against a
-- number with talents in it: only the goal is said.
function ns.StatHave(stat, have)
    local value = have and tonumber(have[stat.kind])
    if not value or stat.gearOnly then
        return stat.enough and ((stat.gearOnly and "%s from gear" or "enough at %s"):format(stat.enough)) or nil, false
    end
    local text = Plain(value, stat.kind ~= "defense")
    if not stat.enough then return text, false end
    local need = 0
    for number in stat.enough:gmatch("[%d%.]+") do need = math.max(need, tonumber(number) or 0) end
    if value + 0.001 >= need then return text .. ", enough", true end
    return text .. " of " .. stat.enough, false
end

-- A spec's stats as AuctionMate counts them, most important first:
-- { { kind, word, does, enough, leveling } }, and the words of the common
-- stats that are little use to it. Nil for a spec it doesn't know.
function ns.StatGuide(key)
    local weights = ns.SpecWeights(key)
    if not weights then return nil end
    local list = ns.STAT_PRIORITY[key]
    local rows, seen = {}, {}
    local function Add(kind, weight, words)
        if seen[kind] or not weight then return end
        seen[kind] = true
        local enough, leveling
        if words then enough, leveling = Enough(words) end
        rows[#rows + 1] = { kind = kind, word = WORDS[kind], does = Does(kind, key), enough = enough, leveling = leveling,
            gearOnly = words ~= nil and words:lower():find("from gear", 1, true) ~= nil or nil, weight = weight, at = #rows }
    end
    for _, words in ipairs(list) do
        local lower = words:lower()
        local reduced = lower:find("reduced", 1, true)
        for _, phrase in ipairs(PHRASES) do
            if phrase[2] and lower:find(phrase[1], 1, true) and not (reduced and phrase[2] ~= "expertise") then Add(phrase[2], weights[phrase[2]], words) end
        end
    end
    -- What the guide doesn't name but AuctionMate counts.
    for _, kind in ipairs({ "dps", "ap", "sta", "armor" }) do Add(kind, weights[kind]) end
    table.sort(rows, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.at < b.at
    end)
    local skip = {}
    for _, kind in ipairs({ "str", "agi", "int", "spi", "ap", "spell", "heal" }) do
        if not weights[kind] then skip[#skip + 1] = WORDS[kind] end
    end
    return rows, skip
end

-- The same at a glance: { { label, words, stats } }, best group first.
local GROUPS = { { "Look for", 0.5 }, { "Also good", 0.2 }, { "Fine, but don't pay for it", 0 } }
function ns.StatSheet(key)
    local guide, skip = ns.StatGuide(key)
    if not guide then return nil end
    local class = key:match("^(%u+)/")
    local sheet, at = {}, 1
    for _, group in ipairs(GROUPS) do
        local words, stats = {}, {}
        -- Six at most to look for: a tank's nine were no glance (28 Dec 2026).
        while guide[at] and (guide[at].weight > group[2] or group[2] == 0) and not (#sheet == 0 and #stats >= 6) do
            local stat = guide[at]
            stats[#stats + 1], words[#words + 1] = stat, stat.word
            if stat.kind == "spell" then
                for _, school in ipairs(USES[key] or USES[class] or {}) do words[#words + 1] = school:sub(1, 1):upper() .. school:sub(2) .. " Damage" end
            end
            at = at + 1
        end
        if #stats > 0 then sheet[#sheet + 1] = { label = group[1], words = table.concat(words, ", "), stats = stats } end
    end
    if #skip > 0 then sheet[#sheet + 1] = { label = "Skip", words = table.concat(skip, ", "), skip = true } end
    return sheet, guide
end

-- "Retribution", "Beast Mastery" for "PALADIN/retribution".
function ns.SpecWords(key)
    local spec = type(key) == "string" and key:match("/(.+)$")
    if not spec then return nil end
    return (spec:gsub("%-", " "):gsub("(%a)([%w]*)", function(a, b) return a:upper() .. b end))
end

-- Short build names in TalentMate's build IDs ("paladin-ret-leveling").
local ALIASES = { resto = "restoration", bm = "beast-mastery", mm = "marksmanship", prot = "protection",
    ret = "retribution", sub = "subtlety" }

local function Group()
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
        local ok, group = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        if ok and tonumber(group) then return tonumber(group) end
    end
    if GetActiveTalentGroup then
        local ok, group = pcall(GetActiveTalentGroup)
        if ok and tonumber(group) then return tonumber(group) end
    end
    return 1
end

-- The spec of the build TalentMate follows for this character (its saved
-- data is per character), from the build's ID. Nil without TalentMate, or
-- for a build of your own (its ID doesn't name a spec).
local function FromTalentMate(class)
    local char = TalentMateCharDB
    if type(char) ~= "table" then return nil end
    local id = Group() == 2 and char.build2 or char.build
    if type(id) ~= "string" then return nil end
    local prefix, rest = id:lower():match("^(%a+)%-(.+)$")
    if not prefix or prefix:upper() ~= class then return nil end
    local names, found = TREES[class], nil
    if not names then return nil end
    local function Try(word, spec)
        if (rest == word or rest:sub(1, #word + 1) == word .. "-") and (not found or #word > found[1]) then found = { #word, spec } end
    end
    for _, spec in pairs(names) do Try(spec, spec) end
    for word, spec in pairs(ALIASES) do
        for _, own in pairs(names) do if own == spec then Try(word, spec) end end
    end
    return found and (class .. "/" .. found[2]) or nil
end

-- Points spent in each talent tree: { [tree name] = points }, read from
-- Forever's talent trees (the trait system, as SecondOpinion and MacroKit
-- read them), else the older talent functions. Nil when the game won't say.
local function TreePoints()
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_Traits and C_Traits.GetConfigInfo
            and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo and C_Traits.GetGroupDisplayInfoByTreeID then
        local ok, points = pcall(function()
            local configID = C_ClassTalents.GetActiveConfigID()
            local config = configID and C_Traits.GetConfigInfo(configID)
            local treeID = config and config.treeIDs and config.treeIDs[1]
            if not treeID then return nil end
            local groupTree, out = {}, {}
            for _, display in ipairs(C_Traits.GetGroupDisplayInfoByTreeID(treeID) or {}) do
                if display.displayName then groupTree[display.groupID] = display.displayName; out[display.displayName] = 0 end
            end
            local any = false
            for _, nodeID in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
                local node = C_Traits.GetNodeInfo(configID, nodeID)
                local rank = type(node) == "table" and tonumber(node.currentRank or node.activeRank) or 0
                if rank > 0 then
                    for _, groupID in ipairs(node.groupIDs or {}) do
                        local tree = groupTree[groupID]
                        if tree then out[tree] = out[tree] + rank; any = true; break end
                    end
                end
            end
            return next(out) and out or nil, any
        end)
        if ok and points then return points end
    end
    if GetNumTalentTabs and GetTalentTabInfo then
        local ok, points = pcall(function()
            local out = {}
            for tab = 1, GetNumTalentTabs() or 0 do
                local a, b, c, d, e = GetTalentTabInfo(tab)
                -- Older clients: name, icon, points; newer: id, name, description, icon, points.
                local name = type(a) == "string" and a or b
                local spent = type(a) == "string" and c or e
                if type(name) == "string" then out[name] = tonumber(spent) or 0 end
            end
            return next(out) and out or nil
        end)
        if ok and points then return points end
    end
end

-- Which way this character is going: "PALADIN/retribution", and where
-- that came from. The build TalentMate follows comes first (it's where
-- your points are going, even before they're spent), then the tree with
-- the most points, then the class's usual leveling spec.
-- The tree with the most points: "WARRIOR/arms", or nil with none spent.
-- `prefer` wins a tie.
local function Spent(class, prefer)
    local best, most = nil, 0
    for tree, points in pairs(TreePoints() or {}) do
        local spec = type(tree) == "string" and TREES[class][tree:lower()]
        local key, count = spec and (class .. "/" .. spec), tonumber(points) or 0
        if key and (count > most or (count == most and count > 0 and (key == prefer or (best ~= prefer and key < best)))) then best, most = key, count end
    end
    return best
end

local function MyRecord()
    local guid = UnitGUID and UnitGUID("player")
    if not (ns.db and type(ns.db.chars) == "table" and ns.Usable(guid) and type(guid) == "string") then return nil end
    local record = ns.db.chars[guid]
    return type(record) == "table" and record or nil
end

-- When the build TalentMate follows and the points spent say different
-- things: both, and whether you chose to go by the points. Else nil.
function ns.PathChoice()
    if not UnitClass then return nil end
    local _, class = UnitClass("player")
    if not (class and TREES[class]) then return nil end
    local build = FromTalentMate(class)
    local spent = build and Spent(class, build)
    if not spent or spent == build then return nil end
    local record = MyRecord()
    return { build = build, spent = spent, bySpent = record ~= nil and record.bySpent == true }
end

-- Go by the points spent (true) or by the TalentMate build (false). Kept
-- for this character.
function ns.GoBySpent(on)
    local record = MyRecord()
    if not record then return false end
    record.bySpent = on and true or nil
    ns.ForgetSpec()
    return true
end

local mine, mineFrom
function ns.MySpec()
    if mine then return mine, mineFrom end
    if not UnitClass then return nil end
    local _, class = UnitClass("player")
    if not (class and TREES[class]) then return nil end
    local key = FromTalentMate(class)
    local record = MyRecord()
    local best = (not key or (record and record.bySpent)) and Spent(class, key) or nil
    if key and not best then
        mine, mineFrom = key, "your TalentMate build"
        return mine, mineFrom
    end
    if best then
        mine, mineFrom = best, "your talents"
    else
        mine, mineFrom = class .. "/" .. DEFAULT_SPEC[class], "the usual leveling spec (no talents yet)"
    end
    return mine, mineFrom
end
function ns.ForgetSpec() mine, mineFrom = nil, nil end

-- What a character's spec wants: weights by kind, or nil (unknown spec).
function ns.SpecWeights(key)
    if type(key) ~= "string" or not ns.STAT_PRIORITY[key] then return nil end
    return ns.StatWeights(key)
end
