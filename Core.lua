local addonName, ns = ...

-- AuctionMate: help at the auction house. This file holds the settings,
-- the prices remembered from selling, and the slash command.
--
-- Prices: each time you put something up for sale, the game looks up the
-- current listings; AuctionMate keeps the lowest one (not your own) once a
-- day per item, for the last 14 days, per realm and faction. The usual
-- price is the middle of those days. Where AuctionMate hasn't seen an item
-- yet, JunkMate's auction prices (when JunkMate is installed) stand in.
--
-- With Auctionator installed AuctionMate does nothing at all: Auctionator
-- covers selling, and two helpers on one sell window would fight.

local DEFAULTS = {
    enabled = true,
    -- "Usable by" lines on gear tooltips: which of your characters can use it.
    usableBy = true,
    -- 1.11.0: the full "Usable by" lines only on blue (rare) gear and
    -- better, and on anything while the auction house is open; on green and
    -- white gear just one short "Upgrade for" line when one of your other
    -- characters would wear it. true shows the full lines on all gear.
    usableByAll = false,
    -- An "Auction" price line on item tooltips, when neither JunkMate nor
    -- Auctionator is there to show one (Nedd__ on CurseForge, 2026-12-08).
    priceTooltip = true,
    -- How far under the lowest listing to price: "copper" (1c under),
    -- "percent" (5% under) or "match" (the same price).
    undercut = "copper",
    warn = true,
    -- Cost and profit beside the profession window (Craft.lua).
    craft = true,
    -- Read the whole auction house when it opens, when JunkMate isn't
    -- installed to do it (Prices.lua).
    scan = true,
    -- AuctionMate's own auction house window (House.lua), in place of the
    -- game's; its size: "auto", "compact" or "roomy".
    house = true,
    houseSize = "auto",
    -- Close the bags the game opens with the auction house: the Sell tab
    -- lists what is in them.
    hideBags = true,
}
local KEEP_DAYS = 14
ns.ISSUES = "github.com/bizzal70/AuctionMate/issues"

function ns.Print(message)
    print("|cffd9a066AuctionMate|r: " .. tostring(message))
end

local function Usable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end
ns.Usable = Usable

-- 12345 copper -> "1g 23s 45c".
function ns.Money(copper)
    copper = math.floor(math.abs(copper or 0) + 0.5)
    local gold, silver, rest = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. "c" end
    return table.concat(parts, " ")
end

-- Money with the game's coin pictures where it offers them.
function ns.MoneyText(copper)
    local coins = C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString
    if coins then
        local ok, text = pcall(coins, math.floor(copper + 0.5))
        if ok and Usable(text) and type(text) == "string" then return text end
    end
    return ns.Money(copper)
end

-- For a narrow column: no copper from 1 gold up, no silver from 100 gold
-- up, so the end is never cut off. Rounded up: never less than it costs.
function ns.ShortMoney(copper)
    copper = tonumber(copper) or 0
    local step = copper >= 1000000 and 10000 or copper >= 10000 and 100 or 1
    return ns.MoneyText(math.ceil(copper / step) * step)
end

-- This realm's name, worked out the same way in all the author's addons
-- (AltGlance's way, which holds up on Forever): the game's GetRealmName,
-- or, when Forever gives an empty one, the name last seen for this server
-- (the number in the character's GUID), from `memory`, JunkMate's or
-- AltGlance's records; "Realm <number>" if none has seen it yet.
local function RealmName(memory)
    local guid = UnitGUID and UnitGUID("player")
    local server = type(guid) == "string" and guid:match("^Player%-(%d+)%-") or nil
    local ok, name = pcall(GetRealmName or function() end)
    if ok and type(name) == "string" and name ~= "" and not (issecretvalue and issecretvalue(name)) then
        if server and type(memory) == "table" then memory[server] = name end
        return name
    end
    if not server then return "?" end
    if type(memory) == "table" and memory[server] then return memory[server] end
    local junk = type(JunkMateDB) == "table" and type(JunkMateDB.realmNames) == "table" and JunkMateDB.realmNames[server]
    if type(junk) == "string" then return junk end
    -- AltGlance's records: the name most of this server's characters have
    -- (its own rule, so one stray name can't win).
    local alts = type(AltGlanceDB) == "table" and type(AltGlanceDB.chars) == "table" and AltGlanceDB.chars or {}
    local votes, best, most = {}, nil, 0
    for key, record in pairs(alts) do
        if type(key) == "string" and key:match("^Player%-(%d+)%-") == server and type(record) == "table"
                and type(record.realm) == "string" and record.realm ~= "" then
            local realm = record.realm
            votes[realm] = (votes[realm] or 0) + 1
            if votes[realm] > most or (votes[realm] == most and realm < best) then best, most = realm, votes[realm] end
        end
    end
    if best then return best end
    return "Realm " .. server
end

-- Each faction has its own auction house. The same key as JunkMate's.
function ns.RealmKey()
    local memory
    if ns.db then
        ns.db.realmNames = type(ns.db.realmNames) == "table" and ns.db.realmNames or {}
        memory = ns.db.realmNames
    end
    local faction = UnitFactionGroup and UnitFactionGroup("player") or nil
    return RealmName(memory) .. "-" .. tostring(Usable(faction) and faction or "?")
end

local function History()
    local key = ns.RealmKey()
    ns.db.history = type(ns.db.history) == "table" and ns.db.history or {}
    ns.db.history[key] = ns.db.history[key] or {}
    return ns.db.history[key]
end

local function Today() return math.floor(time() / 86400) end

-- Gear with a random ending ("of Magic", "of the Bear") shares one item ID,
-- but each ending is its own thing with its own price. On Forever the ending
-- is the link's bonus number (after the count of them, the 13th and 14th
-- parts). Its price is kept under "itemID:bonus", beside the item ID's own
-- (the lowest of any ending). Nil for anything without an ending.
local NOT_ENDINGS = { ["3524"] = true }   -- on named dungeon gear; always the same
function ns.VersionKey(itemID, link)
    if type(itemID) ~= "number" or not Usable(link) or type(link) ~= "string" then return nil end
    local parts, body = {}, link:match("item:([%-%d:]+)")
    if not body then return nil end
    for part in (body .. ":"):gmatch("([^:]*):") do parts[#parts + 1] = part end
    if tonumber(parts[1]) ~= itemID then return nil end
    for i = 14, 13 + math.min(tonumber(parts[13]) or 0, 8) do
        if parts[i] and parts[i] ~= "" and not NOT_ENDINGS[parts[i]] then return itemID .. ":" .. parts[i] end
    end
end

-- The full read: a listing's ending, for green to purple gear only (nothing
-- else has one, and asking costs a little time for every listing).
local gearIDs = {}
function ns.ListingVersion(index, itemID, quality)
    if not (Usable(quality) and type(quality) == "number" and quality >= 2 and quality <= 4) then return nil end
    if not C_AuctionHouse.GetReplicateItemLink then return nil end
    if gearIDs[itemID] == nil then
        local classID
        if C_Item and C_Item.GetItemInfoInstant then
            local ok, _, _, _, _, _, class = pcall(C_Item.GetItemInfoInstant, itemID)
            classID = ok and class or nil
        end
        gearIDs[itemID] = classID == nil or classID == 2 or classID == 4
    end
    if not gearIDs[itemID] then return nil end
    local ok, link = pcall(C_AuctionHouse.GetReplicateItemLink, index)
    local read = ok and Usable(link) and type(link) == "string"
    return read and ns.VersionKey(itemID, link) or nil, read
end

-- Notes the lowest listing seen for an item now (copper each).
function ns.NotePrice(itemID, each)
    if not itemID or type(each) ~= "number" or each <= 0 then return end
    local history, today = History(), Today()
    ns.priceVersion = (ns.priceVersion or 0) + 1
    local days = history[itemID] or {}
    history[itemID] = days
    local last = days[#days]
    if last and last[1] == today then
        if each < last[2] then last[2] = each end
    else
        days[#days + 1] = { today, each }
    end
    while #days > 0 and days[1][1] <= today - KEEP_DAYS do table.remove(days, 1) end
end

-- Notes what a look at one item's listings showed: { price, link, mine }.
-- Each ending's lowest; not the item's own price (the lowest of any ending),
-- as the game answers a look-up of one ending with that ending only. Yours
-- aren't a market price.
function ns.NoteVersions(itemID, list)
    local low = {}
    for _, listing in ipairs(list) do
        local version = ns.VersionKey(itemID, listing.link)
        local mine = listing.mine and listing.mine ~= 0
        if version and not mine and type(listing.price) == "number" then
            if not low[version] or listing.price < low[version] then low[version] = listing.price end
        end
    end
    for key, each in pairs(low) do ns.NotePrice(key, each); ns.NoteLive(key, each) end
end

-- Where the dates of the full reads are kept, per auction house:
--  latestAt[key]      when the prices in latest[key] were read;
--  latestOld[key]     { [day] = { [itemID] = price } }: items a later read
--                     didn't find any more, under the day they were last seen
--                     (few: most items are listed again every read);
--  latestUnknown[key] prices from before 1.9.0 had no date: when AuctionMate
--                     first found them undated, so they still go in 30 days.
local function Dates(name, key)
    ns.db[name] = type(ns.db[name]) == "table" and ns.db[name] or {}
    if key then
        if name == "latestOld" then ns.db[name][key] = type(ns.db[name][key]) == "table" and ns.db[name][key] or {} end
        return ns.db[name][key]
    end
    return ns.db[name]
end

-- Forgets what's too old to use: price days past KEEP_DAYS (an item never
-- searched again kept its days forever), items left with none, the flat
-- latest prices of auction houses with no history left, and the records
-- kept under a realm name the game didn't give yet ("-Alliance", from
-- before AuctionMate worked the name out), unless that is where you are.
function ns.PruneHistory()
    local today, current = Today(), ns.RealmKey()
    local history = type(ns.db.history) == "table" and ns.db.history or {}
    for key, items in pairs(history) do
        if type(key) == "string" and key:sub(1, 1) == "-" and key ~= current then
            history[key] = nil
        elseif type(items) == "table" then
            for itemID, days in pairs(items) do
                if type(days) ~= "table" then
                    items[itemID] = nil
                else
                    while #days > 0 and (type(days[1]) ~= "table" or (days[1][1] or 0) <= today - KEEP_DAYS) do table.remove(days, 1) end
                    if #days == 0 then items[itemID] = nil end
                end
            end
            if next(items) == nil and key ~= current then history[key] = nil end
        end
    end
    for _, name in ipairs({ "latest", "latestAt", "latestOld", "latestUnknown", "readItems", "readShort" }) do
        if type(ns.db[name]) == "table" then
            for key in pairs(ns.db[name]) do
                if type(key) == "string" and key:sub(1, 1) == "-" and key ~= current then ns.db[name][key] = nil end
            end
        end
    end
    -- A last read from before 1.22.6 that was a short one: far fewer items
    -- than the day before had left over. Its prices go, once.
    if type(ns.db.latest) == "table" then
        local usual = Dates("readItems")
        for key, items in pairs(ns.db.latest) do
            if type(items) == "table" and usual[key] == nil then
                local now, most = 0, 0
                for itemID in pairs(items) do if type(itemID) == "number" then now = now + 1 end end
                for _, left in pairs(type(ns.db.latestOld) == "table" and type(ns.db.latestOld[key]) == "table" and ns.db.latestOld[key] or {}) do
                    local count = 0
                    for itemID in pairs(type(left) == "table" and left or {}) do if type(itemID) == "number" then count = count + 1 end end
                    most = math.max(most, count)
                end
                if now >= 50 and most >= 200 and now < most * 0.5 then
                    usual[key] = most
                    ns.db.latest[key], Dates("latestAt")[key] = nil, nil
                elseif now >= 200 then
                    usual[key] = now
                end
            end
        end
    end
    -- Full reads: undated prices (saved before 1.9.0) get a date to go by,
    -- and whatever is more than 30 days old goes.
    local now, fresh = time(), 30 * 86400
    if type(ns.db.latest) == "table" then
        local at, unknown = Dates("latestAt"), Dates("latestUnknown")
        for key, items in pairs(ns.db.latest) do
            if type(items) ~= "table" or next(items) == nil then
                if type(items) ~= "table" then ns.db.latest[key] = nil end
            elseif type(at[key]) == "number" then
                if now - at[key] > fresh then ns.db.latest[key], at[key] = nil, nil end
            elseif type(unknown[key]) ~= "number" then
                unknown[key] = now
            elseif now - unknown[key] > fresh then
                ns.db.latest[key], unknown[key] = nil, nil
            end
        end
    end
    if type(ns.db.latestOld) == "table" then
        local oldest = today - fresh / 86400
        for key, byDay in pairs(ns.db.latestOld) do
            if type(byDay) == "table" then
                for day in pairs(byDay) do
                    if type(day) ~= "number" or day < oldest then byDay[day] = nil end
                end
                if next(byDay) == nil then ns.db.latestOld[key] = nil end
            else
                ns.db.latestOld[key] = nil
            end
        end
    end
end

-- The usual price of one: the middle of the days AuctionMate has seen (the
-- lower middle of an even number), or JunkMate's price. Copper and where
-- it came from, or nil.
function ns.LatestStore()
    local key = ns.RealmKey()
    ns.db.latest = type(ns.db.latest) == "table" and ns.db.latest or {}
    ns.db.latest[key] = ns.db.latest[key] or {}
    return ns.db.latest[key]
end

local JUNKMATE_FRESH = 30 * 86400   -- JunkMate's own limit for acting on a price
local FLAT_FRESH = 30 * 86400       -- the same limit for AuctionMate's own full reads
local STALE_DAYS = 3                 -- history this old gives way to a fresher full read

-- A full read has finished: `low` is { [itemID] = copper each } for every
-- item listed now. It replaces the last read; what that read had and this
-- one doesn't keep their price under the day they were last seen.
--
-- A read that got only part of the list sees some things only at a silly
-- price (Linen Cloth at 25 gold, JunkMate, 30 Dec 2026): fewer than half the
-- items a read usually has, or `part` (known to be cut off). Then a price
-- from the last week stays when the new one is higher. Three short reads in
-- a row, and the auction house really is that empty. Also returns whether it
-- was a short one.
local SHORT, ENOUGH, SHORT_IN_A_ROW, STANDS = 0.5, 200, 3, 7 * 86400
local FlatPrice
local function CountItems(items)
    local count = 0
    for itemID in pairs(items) do if type(itemID) == "number" then count = count + 1 end end
    return count
end
function ns.StoreFullRead(low, part)
    local key = ns.RealmKey()
    local old, oldAt = ns.LatestStore(), Dates("latestAt")[key]
    local usual, shorts, size = Dates("readItems"), Dates("readShort"), CountItems(low)
    local short = part and true or false
    if not short then
        local before = tonumber(usual[key]) or CountItems(old)
        if before >= ENOUGH and size < before * SHORT then
            usual[key] = before
            shorts[key] = (tonumber(shorts[key]) or 0) + 1
            short = shorts[key] < SHORT_IN_A_ROW
        end
        if not short then usual[key], shorts[key] = size, nil end
    end
    local fresh, count = {}, 0
    for itemID, each in pairs(low) do
        each = math.floor(each + 0.5)
        local had, at
        if short then had, at = FlatPrice(itemID) end
        -- (left out, its last price is kept below, under its own day)
        if not (had and at and each > had and time() - at < STANDS) then fresh[itemID] = each end
        if type(itemID) == "number" then count = count + 1 end   -- an ending isn't another item
    end
    -- Undated prices (from before 1.9.0) that weren't seen again are of no
    -- known age: they're let go.
    if type(oldAt) == "number" then
        local older = Dates("latestOld", key)
        local day = math.floor(oldAt / 86400)
        for itemID, each in pairs(old) do
            if not fresh[itemID] then
                older[day] = older[day] or {}
                older[day][itemID] = each
            end
        end
    end
    ns.db.latest[key] = fresh
    Dates("latestAt")[key] = time()
    Dates("latestUnknown")[key] = nil
    ns.priceVersion = (ns.priceVersion or 0) + 1
    return count, short
end

-- AuctionMate's own full-read price for an item, and when it was read
-- (nil: before 1.9.0, date unknown), or nil when it has none, or only one
-- older than 30 days.
function FlatPrice(itemID)
    local key = ns.RealmKey()
    local latest = type(ns.db.latest) == "table" and ns.db.latest[key]
    local flat = type(latest) == "table" and latest[itemID]
    if type(flat) == "number" and flat > 0 then
        local at = type(ns.db.latestAt) == "table" and ns.db.latestAt[key]
        if type(at) == "number" then
            if time() - at <= FLAT_FRESH then return flat, at end
        else
            local since = type(ns.db.latestUnknown) == "table" and ns.db.latestUnknown[key]
            if not (type(since) == "number" and time() - since > FLAT_FRESH) then return flat, nil end
        end
    end
    -- Not in the last read: the newest earlier day that had it.
    local older = type(ns.db.latestOld) == "table" and ns.db.latestOld[key]
    if type(older) ~= "table" then return nil end
    local bestDay, bestPrice
    local oldest = Today() - FLAT_FRESH / 86400
    for day, items in pairs(older) do
        local each = type(items) == "table" and items[itemID]
        if type(day) == "number" and day >= oldest and type(each) == "number" and each > 0 and (not bestDay or day > bestDay) then
            bestDay, bestPrice = day, each
        end
    end
    if bestDay then return bestPrice, bestDay * 86400 end
end

-- JunkMate's price for an item and when it was seen (nil when unknown),
-- or nil when it has none recent enough.
local function JunkMatePrice(itemID)
    local junk = type(JunkMateDB) == "table" and type(JunkMateDB.auction) == "table" and JunkMateDB.auction[ns.RealmKey()]
    local price = type(junk) == "table" and type(junk.prices) == "table" and junk.prices[itemID]
    if not (type(price) == "number" and price > 0) then return nil end
    local seen = type(junk.seen) == "table" and tonumber(junk.seen[itemID]) or nil
    if seen and time() - seen > JUNKMATE_FRESH then return nil end
    return price, seen
end

-- Copper each, where it came from ("AuctionMate" or "JunkMate"), how many
-- days of prices it rests on (nil for a single full read), and, when it's
-- one sighting, when that was (time(), or nil when not known). Prices more
-- than 30 days old aren't used.
-- With a link to gear with a random ending: that ending's price, or nil
-- when it hasn't been seen (ns.OtherVersions has the others' then).
local Known
function ns.UsualPrice(itemID, link) return Known(ns.VersionKey(itemID, link) or itemID) end
function ns.OtherVersions(itemID, link)
    local version = ns.VersionKey(itemID, link)
    if not version or Known(version) then return nil end
    -- What they cost now, not usually: the newest price there is.
    local days = History()[itemID]
    local last = days and days[#days]
    local each, seen = FlatPrice(itemID)
    local junk, junkSeen = JunkMatePrice(itemID)
    if junk and not (each and seen and junkSeen and seen > junkSeen) then each, seen = junk, junkSeen end
    if last and not (each and (not seen or math.floor(seen / 86400) >= last[1])) then each = last[2] end
    return each
end
-- What one costs now, not usually: copper each, whether it was listed when
-- the auction house was last read (or found by a search today), and when
-- that price was seen. `since`: ns.ListedSince(), for many items at once.
function ns.ListedSince()
    local junk = type(JunkMateDB) == "table" and type(JunkMateDB.auction) == "table" and JunkMateDB.auction[ns.RealmKey()]
    if type(junk) ~= "table" or type(junk.seen) ~= "table" or type(junk.lastScan) ~= "number" then return nil end
    -- Half way through a read nobody knows what's gone; a read the game
    -- never answered says nothing either.
    if type(JunkMateScan) == "table" and JunkMateScan.reading then return nil end
    local count = 0
    for _, when in pairs(junk.seen) do
        if type(when) == "number" and when >= junk.lastScan then
            count = count + 1
            if count >= 50 then return junk.lastScan end
        end
    end
end
-- What a search just now showed for one item, newer than the last read:
-- its lowest price, or false when there was none left.
ns.live = {}
function ns.NoteLive(key, each)
    if key == nil then return end
    ns.live[key] = { each = each, at = time() }
    ns.priceVersion = (ns.priceVersion or 0) + 1
end
function ns.NowPrice(key, since)
    local realm = ns.RealmKey()
    local latest = type(ns.db.latest) == "table" and ns.db.latest[realm]
    local each, seen = FlatPrice(key)
    local listed = each ~= nil and type(latest) == "table" and latest[key] ~= nil and not (since and (not seen or seen < since))
    local junk, junkSeen = JunkMatePrice(key)
    if junk and (not each or not seen or (junkSeen and junkSeen >= seen)) then
        each, seen = junk, junkSeen
        listed = not since or (junkSeen ~= nil and junkSeen >= since)
    end
    local days = History()[key]
    local last = days and days[#days]
    if last and not listed and last[1] == Today() then each, seen, listed = last[2], last[1] * 86400, true end
    local live = ns.live[key]
    if live and live.at >= (seen or 0) then return live.each or each, live.each and true or false, live.at end
    return each, listed, seen
end
function Known(itemID)
    local days = History()[itemID]
    local junkPrice, junkSeen = JunkMatePrice(itemID)
    if days and #days > 0 then
        local newest = days[#days][1]
        local junkDay = junkSeen and math.floor(junkSeen / 86400)
        -- A JunkMate read days newer than anything searched here wins.
        if not (junkDay and newest < Today() - STALE_DAYS and junkDay > newest) then
            -- Two days that don't agree don't make a usual price: the newer
            -- is only the last one seen.
            local one, two = days[1][2], days[2] and days[2][2]
            if #days == 2 and math.max(one, two) > 1.5 * math.min(one, two) then return two, "AuctionMate", 1, days[2][1] * 86400 end
            if #days == 1 then return one, "AuctionMate", 1, days[1][1] * 86400 end
            local sorted = {}
            for i, day in ipairs(days) do sorted[i] = day[2] end
            table.sort(sorted)
            return sorted[math.floor((#sorted + 1) / 2)], "AuctionMate", #days
        end
    end
    local flat, flatSeen = FlatPrice(itemID)
    -- Both: the newer read (JunkMate's when either date isn't known).
    if flat and junkPrice and not (flatSeen and junkSeen and flatSeen > junkSeen) then flat = nil end
    if flat then return flat, "AuctionMate", nil, flatSeen end
    if junkPrice then return junkPrice, "JunkMate", nil, junkSeen end
end

-- The auction price on an item's tooltip: "Auction (usual over 5 days)
-- 12s 40c each", and the stack's worth when there's more than one. Only
-- when neither JunkMate nor Auctionator puts one there already, so there
-- is never a second. Nothing for items with no price (soulbound ones
-- never get one).
function ns.AddPriceLine(tooltip, data)
    -- /auctionmate off silences the tooltips too (ns.Active() is also false
    -- with Auctionator, which is checked on its own below).
    if not (ns.db and ns.db.enabled and ns.db.priceTooltip ~= false) then return end
    if ns.JunkMateLoaded and ns.JunkMateLoaded() then return end
    if ns.AuctionatorLoaded() then return end
    local itemID = data and data.id
    if not Usable(itemID) or type(itemID) ~= "number" then return end
    local link = Usable(data.hyperlink) and data.hyperlink or nil
    if not link and tooltip.GetItem then
        local ok, _, shown = pcall(tooltip.GetItem, tooltip)
        link = ok and Usable(shown) and shown or nil
    end
    local each, source, days, seen = ns.UsualPrice(itemID, link)
    local other = not each and ns.OtherVersions(itemID, link)
    if other then
        tooltip:AddDoubleLine("Auction (other versions)", "from " .. ns.MoneyText(other), 1, 0.82, 0.4, 1, 1, 1)
        tooltip:Show()
        return
    end
    if not each then return end
    local word = ns.PriceWord(source, days, false, seen)
    local right = ns.MoneyText(each) .. " each"
    local count = 1
    if tooltip.GetOwner then
        local ok, owner = pcall(tooltip.GetOwner, tooltip)
        local shown = ok and owner and owner.count
        if type(shown) == "number" and shown > 1 then count = shown end
    end
    if count > 1 then right = right .. ", " .. ns.MoneyText(each * count) .. " for " .. count end
    tooltip:AddDoubleLine("Auction (" .. word .. ")", right, 1, 0.82, 0.4, 1, 1, 1)
    tooltip:Show()
end

-- The words for a price from ns.UsualPrice: "usual" only when several days
-- back it up, else "last seen", with how long ago when that's a day or
-- more ("last seen 12 days ago": a price that old may have moved).
-- `capital` starts it with a capital letter; `seen` is when it was seen
-- (the 4th value of ns.UsualPrice; nil when not known).
function ns.PriceWord(source, days, capital, seen)
    local word = (days and days >= 2) and ("usual (over %d days)"):format(days) or "last seen"
    if not (days and days >= 2) and type(seen) == "number" then
        local ago = Today() - math.floor(seen / 86400)
        if ago == 1 then word = word .. " yesterday" elseif ago >= 2 then word = word .. (" %d days ago"):format(ago) end
    end
    if source == "JunkMate" then word = word .. " (JunkMate's read)" end
    if capital then word = word:sub(1, 1):upper() .. word:sub(2) end
    return word
end

----------------------------------------------------------------------------
-- The look shared with the author's other addons
----------------------------------------------------------------------------

local ACCENT_R, ACCENT_G, ACCENT_B = 0.85, 0.63, 0.40
ns.HEADER = 28

function ns.Fill(frame, r, g, b, a, layer)
    local texture = frame:CreateTexture(nil, layer or "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
end

function ns.Outline(frame, alpha)
    local function Edge(point1, point2, isVertical)
        local edge = frame:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, alpha)
        edge:SetPoint(point1)
        edge:SetPoint(point2)
        if isVertical then edge:SetWidth(1) else edge:SetHeight(1) end
    end
    Edge("TOPLEFT", "TOPRIGHT", false)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", false)
    Edge("TOPLEFT", "BOTTOMLEFT", true)
    Edge("TOPRIGHT", "BOTTOMRIGHT", true)
end

-- A label's drawn width, or nil when the game can't say yet.
function ns.TextWidth(label)
    local ok, width = pcall(label.GetStringWidth, label)
    return ok and type(width) == "number" and width > 0 and width or nil
end

-- A button at least `width` wide, wider when its text needs it (a
-- handheld's larger text: "Search next" ran past the panel's edge).
function ns.Button(parent, text, width, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 20)
    ns.Fill(button, 0.16, 0.12, 0.08, 1)
    ns.Outline(button, 0.45)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.10)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label:SetPoint("CENTER")
    button.label:SetText(text)
    local needed = ns.TextWidth(button.label)
    if needed and needed + 16 > width then button:SetWidth(math.ceil(needed + 16)) end
    button:SetScript("OnClick", function() onClick(button) end)
    return button
end

-- Dresses a window: body, outline, and the header band (dragging it moves
-- the window, which calls onMoved). Returns the header.
function ns.StyleWindow(frame, onClose, onMoved)
    ns.Fill(frame, 0.05, 0.05, 0.06, 0.96)
    ns.Outline(frame, 0.55)
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(ns.HEADER)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() frame:StartMoving() end)
    header:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        if onMoved then onMoved(frame) end
    end)
    ns.Fill(header, 0.16, 0.12, 0.08, 1)
    header.title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header.title:SetPoint("LEFT", 10, 0)
    header.title:SetText("AuctionMate")
    header.title:SetTextColor(1, 0.9, 0.75)
    local close = CreateFrame("Button", nil, header)
    close:SetSize(ns.HEADER - 4, ns.HEADER - 4)
    close:SetPoint("RIGHT", -2, 0)
    local closeHover = close:CreateTexture(nil, "HIGHLIGHT")
    closeHover:SetAllPoints()
    closeHover:SetColorTexture(0.9, 0.2, 0.2, 0.45)
    local closeLabel = close:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    closeLabel:SetPoint("CENTER")
    closeLabel:SetText("x")
    close:SetScript("OnClick", function() if onClose then onClose() else frame:Hide() end end)
    header.close = close
    return header
end

function ns.AuctionatorLoaded()
    return type(Auctionator) == "table"
end

-- Whether AuctionMate should act now.
function ns.Active()
    return ns.db ~= nil and ns.db.enabled and not ns.AuctionatorLoaded()
end

local UNDERCUTS = { "copper", "percent", "match" }
local UNDERCUT_TEXT = { copper = "1 copper under the lowest", percent = "5% under the lowest", match = "the same as the lowest" }
function ns.UndercutText(mode) return UNDERCUT_TEXT[mode or ns.db.undercut] or UNDERCUT_TEXT.copper end
function ns.NextUndercut()
    local current = 1
    for i, mode in ipairs(UNDERCUTS) do if mode == ns.db.undercut then current = i end end
    ns.db.undercut = UNDERCUTS[current % #UNDERCUTS + 1]
    return ns.db.undercut
end

-- The price to post at, given the lowest listing (copper each) and whether
-- that listing is your own: never undercut yourself.
function ns.PostPrice(lowest, ownLowest)
    if type(lowest) ~= "number" or lowest <= 0 then return nil end
    if ownLowest or ns.db.undercut == "match" then return lowest end
    if ns.db.undercut == "percent" then
        -- Whole silver above a gold, so the price doesn't look odd.
        local price = lowest * 0.95
        if price >= 10000 then price = math.floor(price / 100) * 100 end
        return math.max(1, math.floor(price))
    end
    return math.max(1, lowest - 1)
end

----------------------------------------------------------------------------
-- Which of your characters can use a piece of gear (for the tooltip)
----------------------------------------------------------------------------

local function Set(list) local set = {} for _, v in ipairs(list) do set[v] = true end return set end
-- The heaviest armour a class wears: from level 40, and before (the same
-- rules as JunkMate's).
local ARMOR_TYPES = {
    WARRIOR = { 4, 3 }, PALADIN = { 4, 3 }, HUNTER = { 3, 2 }, SHAMAN = { 3, 2 },
    ROGUE = { 2, 2 }, DRUID = { 2, 2 }, MAGE = { 1, 1 }, PRIEST = { 1, 1 }, WARLOCK = { 1, 1 },
}
local SHIELDS = Set({ "WARRIOR", "PALADIN", "SHAMAN" })
local RELICS = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
-- Weapon kinds each class can learn: axes 0/1, bow 2, gun 3, maces 4/5,
-- polearm 6, swords 7/8, staff 10, fist 13, dagger 15, thrown 16,
-- crossbow 18, wand 19.
local WEAPONS = {
    WARRIOR = Set({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }),
    PALADIN = Set({ 0, 1, 4, 5, 6, 7, 8 }),
    HUNTER = Set({ 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }),
    ROGUE = Set({ 2, 3, 4, 7, 13, 15, 16, 18 }),
    PRIEST = Set({ 4, 10, 15, 19 }),
    SHAMAN = Set({ 0, 1, 4, 5, 10, 13, 15 }),
    MAGE = Set({ 7, 10, 15, 19 }),
    WARLOCK = Set({ 7, 10, 15, 19 }),
    DRUID = Set({ 4, 5, 10, 13, 15 }),
}

-- The level a class can use this gear from (the item's own level need, and
-- for armour a class only wears from 40, 40), or nil if it never can.
-- facts: { classID, subclassID, equipLoc, minLevel }.
function ns.GearLevelFor(facts, class)
    local need = math.max(1, tonumber(facts.minLevel) or 1)
    local sub = facts.subclassID
    if facts.classID == 4 then
        if facts.equipLoc == "INVTYPE_CLOAK" or not sub or sub == 0 or sub == 5 then return need end
        if sub == 6 then return SHIELDS[class] and need or nil end
        if RELICS[sub] then return RELICS[sub] == class and need or nil end
        if sub >= 1 and sub <= 4 then
            local types = ARMOR_TYPES[class]
            if not types then return need end
            if sub <= types[2] then return need end
            if sub <= types[1] then return math.max(need, 40) end
            return nil
        end
        return need
    elseif facts.classID == 2 then
        local allowed = WEAPONS[class]
        if not allowed or sub == 14 or sub == 20 then return need end
        return allowed[sub] and need or nil
    end
end

-- What this character wears: { [slot] = item link }, so another character
-- can see what a piece of gear would change for this one. Nil if the game
-- won't say.
function ns.WornGear()
    if not GetInventoryItemLink then return nil end
    local gear, any = {}, false
    for slot = 1, 18 do
        if slot ~= 4 then
            local ok, link = pcall(GetInventoryItemLink, "player", slot)
            if ok and Usable(link) and type(link) == "string" then gear[slot] = link; any = true end
        end
    end
    return any and gear or nil
end

-- Where each kind of gear is worn (the weaker of two places counts).
local SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16, 17, both = true },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 },
}
-- The stats worth naming, first to last, in plain words.
local STAT_ORDER = { "ITEM_MOD_DAMAGE_PER_SECOND_SHORT", "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT",
    "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_INTELLECT_SHORT", "ITEM_MOD_SPIRIT_SHORT", "RESISTANCE0_NAME" }
local STAT_WORDS = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "damage per second", RESISTANCE0_NAME = "Armor",
    ITEM_MOD_STRENGTH_SHORT = "Strength", ITEM_MOD_AGILITY_SHORT = "Agility", ITEM_MOD_STAMINA_SHORT = "Stamina",
    ITEM_MOD_INTELLECT_SHORT = "Intellect", ITEM_MOD_SPIRIT_SHORT = "Spirit" }
local function StatWords(key)
    if STAT_WORDS[key] then return STAT_WORDS[key] end
    local game = _G[key]
    if type(game) == "string" and game ~= "" and not game:find("%%") then return game end
    local words = tostring(key):gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower()
    return (words:gsub("^%l", string.upper))
end

-- An item's stats, or nil if the game hasn't loaded it.
function ns.ItemStats(link)
    local get = (C_Item and C_Item.GetItemStats) or GetItemStats
    if type(get) ~= "function" or type(link) ~= "string" then return nil end
    local ok, stats = pcall(get, link)
    if not (ok and type(stats) == "table") then return nil end
    return stats
end
local function Total(stats)
    local sum = 0
    for _, value in pairs(stats or {}) do sum = sum + (tonumber(value) or 0) end
    return sum
end

-- One value per stat: the game can name a stat twice (a resistance under
-- two names), which would be counted twice.
local function ByWord(stats)
    local out = {}
    for key, value in pairs(stats or {}) do
        value = tonumber(value) or 0
        local word = StatWords(key)
        local id = word:lower()
        local old = out[id]
        if not old or math.abs(value) > math.abs(old.value) then out[id] = { key = key, word = word, value = value } end
    end
    return out
end

-- What's worn where `equipLoc` goes: stats (by word), and the item names.
-- Nil when the game hasn't loaded something yet; {} stats for an empty slot.
local function Worn(equipLoc, gear)
    local slots = SLOTS[equipLoc]
    if not (slots and type(gear) == "table") then return nil end
    local worn, names
    if slots.both then
        worn, names = {}, {}
        for _, slot in ipairs(slots) do
            if gear[slot] then
                local stats = ns.ItemStats(gear[slot])
                if not stats then return nil end
                for key, value in pairs(stats) do worn[key] = (worn[key] or 0) + (tonumber(value) or 0) end
                names[#names + 1] = gear[slot]:match("%[(.-)%]")
            end
        end
    else
        for _, slot in ipairs(slots) do
            if not gear[slot] then worn, names = {}, {}; break end
            local stats = ns.ItemStats(gear[slot])
            if not stats then return nil end
            if not worn or Total(stats) < Total(worn) then worn, names = stats, { gear[slot]:match("%[(.-)%]") } end
        end
    end
    return worn, names
end

-- The changes, by word: { { key, word, change } }, in no order.
local function Changes(new, worn)
    local a, b, seen, out = ByWord(new), ByWord(worn), {}, {}
    for id in pairs(a) do seen[id] = true end
    for id in pairs(b) do seen[id] = true end
    for id in pairs(seen) do
        local entry = a[id] or b[id]
        local change = (a[id] and a[id].value or 0) - (b[id] and b[id].value or 0)
        if math.abs(change) >= 0.05 then out[#out + 1] = { key = entry.key, word = entry.word, change = change } end
    end
    return out
end

local function Number(change, key)
    local number = key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" and ("%.1f"):format(math.abs(change)) or tostring(math.floor(math.abs(change) + 0.5))
    return (change > 0 and "+" or "-") .. number
end

-- What wearing `link` would change for a character who wears `gear`:
-- "+3.1 damage per second, +6 Stamina, -2 Strength" and a colour (green
-- all better, red all worse, yellow mixed), or nil when it can't be told.
function ns.GearChange(link, equipLoc, gear)
    local new = ns.ItemStats(link)
    if not new then return nil end
    local worn = Worn(equipLoc, gear)
    if not worn then return nil end
    if not next(worn) then return "fills an empty slot", 0.4, 1, 0.4 end
    local rank = {}
    for index, key in ipairs(STAT_ORDER) do rank[key] = index end
    local list = Changes(new, worn)
    table.sort(list, function(x, y)
        local rx, ry = rank[x.key] or 100, rank[y.key] or 100
        if rx ~= ry then return rx < ry end
        return x.word < y.word
    end)
    local parts, up, down = {}, false, false
    for _, entry in ipairs(list) do
        parts[#parts + 1] = Number(entry.change, entry.key) .. " " .. entry.word
        if entry.change > 0 then up = true else down = true end
    end
    if #parts == 0 then return "no change", 0.7, 0.7, 0.7 end
    if up and not down then return table.concat(parts, ", "), 0.4, 1, 0.4 end
    if down and not up then return table.concat(parts, ", "), 1, 0.4, 0.4 end
    return table.concat(parts, ", "), 1, 0.82, 0.3
end

-- How much each stat matters to a class, roughly: the verdict and the order
-- of the stats come from this. Stats not named here count half.
local WEIGHTS = {
    WARRIOR = { STRENGTH = 1, AGILITY = 0.6, STAMINA = 0.7, INTELLECT = 0, SPIRIT = 0.1, DPS = 2 },
    PALADIN = { STRENGTH = 1, AGILITY = 0.4, STAMINA = 0.7, INTELLECT = 0.6, SPIRIT = 0.3, DPS = 2 },
    ROGUE = { STRENGTH = 0.4, AGILITY = 1, STAMINA = 0.6, INTELLECT = 0, SPIRIT = 0.1, DPS = 2 },
    HUNTER = { STRENGTH = 0.2, AGILITY = 1, STAMINA = 0.6, INTELLECT = 0.4, SPIRIT = 0.2, DPS = 1.5 },
    SHAMAN = { STRENGTH = 0.6, AGILITY = 0.5, STAMINA = 0.6, INTELLECT = 0.8, SPIRIT = 0.4, DPS = 1.5 },
    DRUID = { STRENGTH = 0.6, AGILITY = 0.6, STAMINA = 0.6, INTELLECT = 0.8, SPIRIT = 0.5, DPS = 0.8 },
    PRIEST = { STRENGTH = 0, AGILITY = 0, STAMINA = 0.6, INTELLECT = 1, SPIRIT = 0.8, DPS = 0.2 },
    MAGE = { STRENGTH = 0, AGILITY = 0, STAMINA = 0.6, INTELLECT = 1, SPIRIT = 0.6, DPS = 0.2 },
    WARLOCK = { STRENGTH = 0, AGILITY = 0, STAMINA = 0.7, INTELLECT = 1, SPIRIT = 0.4, DPS = 0.2 },
}
local WEIGHT_KEYS = { ITEM_MOD_STRENGTH_SHORT = "STRENGTH", ITEM_MOD_AGILITY_SHORT = "AGILITY", ITEM_MOD_STAMINA_SHORT = "STAMINA",
    ITEM_MOD_INTELLECT_SHORT = "INTELLECT", ITEM_MOD_SPIRIT_SHORT = "SPIRIT", ITEM_MOD_DAMAGE_PER_SECOND_SHORT = "DPS" }
local function Weight(classFile, entry, spec)
    -- With the character's spec: what its stat priority says (a stat it
    -- doesn't list is a small change).
    if spec and ns.StatKind then
        local kind = ns.StatKind(entry.key)
        -- Spell Power heals too: it counts for a healer whose guide only
        -- names healing (as in GearScore).
        if kind == "spell" and not spec.spell and spec.heal and tostring(entry.key):upper():find("SPELL_POWER", 1, true) then kind = "heal" end
        local weight = kind and spec[kind]
        -- Damage of a school the spec doesn't cast is worth nothing.
        if not weight then return ns.SCHOOL[kind or ""] and 0 or 0.05, true end
        return weight * (ns.PER_POINT[kind] or 1), false
    end
    if entry.key == "RESISTANCE0_NAME" then return 0.03 end
    if entry.word:lower():find("resist", 1, true) then return 0.05, true end
    local name = WEIGHT_KEYS[entry.key]
    local weights = WEIGHTS[classFile]
    if not name then return 0.5 end
    if not weights then return name == "DPS" and 1 or 0.5 end
    local weight = weights[name] or 0.5
    return weight, weight == 0
end

-- Spell Power and Spell Damage are one thing to somebody who casts for
-- damage: "+3 Spell Damage, -2 Spell Power" is +1 (seen 28 Dec 2026).
local function OneSpell(list, spec)
    if not (spec and spec.spell and ns.StatKind) then return list end
    local out, one = {}, nil
    for _, entry in ipairs(list) do
        if ns.StatKind(entry.key) ~= "spell" then out[#out + 1] = entry
        elseif one then one.change, one.word = one.change + entry.change, "Spell Damage"
        else one = { key = entry.key, word = entry.word, change = entry.change } end
    end
    if one and math.abs(one.change) >= 0.05 then out[#out + 1] = one end
    return out
end

-- Specs built around a shield: a two-hander, or anything else in the off
-- hand, is never an upgrade for them, whatever its stats add up to (seen
-- 2026-12-20: a two-handed sword suggested to a Protection warrior, its
-- Stamina outweighing the shield's Armor).
local SHIELD_SPECS = { ["WARRIOR/protection"] = true, ["PALADIN/protection"] = true }
local NO_SHIELD = { INVTYPE_2HWEAPON = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_HOLDABLE = true }
function ns.CostsShield(specKey, equipLoc)
    return SHIELD_SPECS[specKey] == true and NO_SHIELD[equipLoc] == true
end

-- The comparison for one character: { verdict = "better", "same" or
-- "worse", stats = { { text, up } } (what matters to the class first),
-- small = how many small changes were left out, instead = what it replaces
-- ("Militia Dagger"), empty = fills an empty slot }, or nil.
-- specKey ("PALADIN/retribution"): judge by that spec's stat priority, and
-- give `gain` (how much better, in its weighted points).
-- `stats`: the item's, when they're known already.
function ns.GearCompare(link, equipLoc, gear, classFile, specKey, stats)
    local new = stats or ns.ItemStats(link)
    if not new then return nil end
    local worn, names = Worn(equipLoc, gear)
    if not worn then return nil end
    local result = { stats = {}, small = 0 }
    if #names > 0 then result.instead = table.concat(names, " and ") end
    if not next(worn) then
        result.verdict, result.empty = "better", true
        local weights = ns.SpecWeights and ns.SpecWeights(specKey)
        result.spec = weights and specKey or nil
        if weights then
            result.gain = ns.GearScore(new, weights)
        else
            -- What it adds, weighed for the class.
            local gain = 0
            for _, entry in ipairs(Changes(new, {})) do gain = gain + entry.change * (Weight(classFile, entry)) end
            result.gain = gain
        end
        -- What it brings, so an empty slot's choices can be compared: what
        -- matters to them first, and nothing they have no use for ("Frost
        -- Damage" for a paladin was shown as a gain, 28 Dec 2026).
        local list = OneSpell(Changes(new, {}), weights)
        for _, entry in ipairs(list) do entry.weight, entry.small = Weight(classFile, entry, weights) end
        table.sort(list, function(x, y)
            if x.weight ~= y.weight then return x.weight > y.weight end
            return x.word < y.word
        end)
        for _, entry in ipairs(list) do
            if entry.small then result.small = result.small + 1
            elseif entry.change > 0 then result.stats[#result.stats + 1] = { text = Number(entry.change, entry.key) .. " " .. entry.word, up = true, kind = ns.StatKind and ns.StatKind(entry.key) } end
        end
        return result
    end
    local spec = ns.SpecWeights and ns.SpecWeights(specKey)
    result.spec = spec and specKey or nil
    local list, score, up, down = OneSpell(Changes(new, worn), spec), 0, false, false
    for _, entry in ipairs(list) do
        local weight, small = Weight(classFile, entry, spec)
        entry.weight, entry.small = weight, small
        score = score + entry.change * weight
        if not small then
            if entry.change > 0 then up = true else down = true end
        end
    end
    result.gain = score
    table.sort(list, function(x, y)
        local dx, dy = x.key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" and not x.small, y.key == "ITEM_MOD_DAMAGE_PER_SECOND_SHORT" and not y.small
        if dx ~= dy then return dx end
        if x.weight ~= y.weight then return x.weight > y.weight end
        return x.word < y.word
    end)
    for _, entry in ipairs(list) do
        if entry.small then
            result.small = result.small + 1
            if entry.change < 0 then
                result.minor = result.minor or {}
                table.insert(result.minor, Number(entry.change, entry.key):sub(2) .. " " .. entry.word)
            end
        else result.stats[#result.stats + 1] = { text = Number(entry.change, entry.key) .. " " .. entry.word, up = entry.change > 0, kind = ns.StatKind and ns.StatKind(entry.key) } end
    end
    if up and not down then result.verdict = "better"
    elseif down and not up then result.verdict = "worse"
    elseif score >= 1 then result.verdict = "better"
    elseif score <= -1 then result.verdict = "worse"
    else result.verdict = "same" end
    -- It would take off the shield their spec is built around.
    if gear[17] and ns.CostsShield(specKey, equipLoc) then
        result.verdict, result.gain = "worse", math.min(score, -1)
        table.insert(result.stats, 1, { text = "no shield", up = false })
    end
    return result
end

local VERDICTS = { better = { "Better", 0.4, 1, 0.4 }, same = { "About the same", 1, 0.82, 0.3 }, worse = { "Worse", 1, 0.4, 0.4 } }
ns.VERDICTS = VERDICTS
ns.WornStats = Worn

-- The stats as one line: gains green, losses red, small changes grey.
-- `short`: for a column that may cut it off: the main gain, then what's lost.
function ns.CompareText(result, short)
    if result.empty and #result.stats == 0 then return "fills an empty slot" end
    local parts = {}
    local stats = result.stats
    if short and stats[1] then
        stats = { stats[1] }
        for _, up in ipairs({ false, true }) do
            for index = 2, #result.stats do
                if result.stats[index].up == up then stats[#stats + 1] = result.stats[index] end
            end
        end
    end
    for _, stat in ipairs(stats) do
        parts[#parts + 1] = (stat.up and "|cff66ff66" or "|cffff6666") .. stat.text .. "|r"
    end
    local text = table.concat(parts, ", ")
    -- Cut off in a column ("+1 sma..."), and the strip says it in full.
    if result.small > 0 and not (short and #parts > 0) then
        local small = ("(%s%d small change%s)"):format(#parts > 0 and "+" or "", result.small, result.small == 1 and "" or "s")
        text = text .. (text ~= "" and "  " or "") .. "|cff999999" .. small .. "|r"
    end
    if text == "" then text = "|cffb3b3b3no change|r" end
    if result.empty then text = text .. "  |cff999999(empty slot)|r" end
    return text
end

-- This character, kept so the tooltip knows your characters even without
-- AltGlance: name, class and level, by character (GUID).
function ns.RecordCharacter()
    local guid = UnitGUID and UnitGUID("player")
    if not (ns.db and Usable(guid) and type(guid) == "string" and UnitName and UnitClass and UnitLevel) then return end
    local name = UnitName("player")
    local _, class = UnitClass("player")
    local level = UnitLevel("player")
    if not (Usable(name) and Usable(class) and Usable(level)) then return end
    ns.db.chars = type(ns.db.chars) == "table" and ns.db.chars or {}
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local old = ns.db.chars[guid]
    local spec, specFrom
    if ns.MySpec then spec, specFrom = ns.MySpec() end
    -- Being played, so not deleted: never taken off by itself again.
    local keep = type(old) == "table" and old.keep or nil
    if type(ns.db.absent) == "table" and ns.db.absent[guid] then ns.db.absent[guid], keep = nil, true end
    local full
    if GetUnitName then
        local ok, text = pcall(GetUnitName, "player", true)
        if ok and Usable(text) and type(text) == "string" and text ~= "" then full = text end
    end
    ns.db.chars[guid] = { fullName = full or (type(old) == "table" and old.fullName) or nil, keep = keep, name = name, classFile = class, level = level, spec = spec, specFrom = specFrom,
        faction = Usable(faction) and faction or nil, seen = time(),
        gear = ns.WornGear() or (type(old) == "table" and old.gear) or nil,
        have = ns.StatsNow and ns.StatsNow(spec) or (type(old) == "table" and old.have) or nil,
        bySpent = type(old) == "table" and old.bySpent or nil }
    -- The 30 most recently played are plenty.
    local keys = {}
    for key, record in pairs(ns.db.chars) do keys[#keys + 1] = { key = key, seen = type(record) == "table" and record.seen or 0 } end
    if #keys > 30 then
        table.sort(keys, function(a, b) return a.seen > b.seen end)
        for i = 31, #keys do ns.db.chars[keys[i].key] = nil end
    end
    -- A new level, gear or talents: what the tooltips and the auction list
    -- kept about who can use what is out of date.
    if ns.ForgetBetter then ns.ForgetBetter() end
    if ns.GotGifts then ns.Try("GotGifts", ns.GotGifts, guid) end
end

-- Whether a character is one you no longer have: the game doesn't know them
-- any more (ns.CheckAccount here, or MailMate's), or they were taken off in
-- AltGlance, JunkMate, MailMate or BagMate; and not played since.
local function Gone(key, record)
    if key == (UnitGUID and UnitGUID("player")) then return false end
    local alts = type(AltGlanceDB) == "table" and type(AltGlanceDB.chars) == "table" and AltGlanceDB.chars or {}
    local seen = math.max(tonumber(record.seen) or 0, tonumber(type(alts[key]) == "table" and alts[key].seen) or 0)
    for _, name in ipairs({ "AuctionMateDB", "AltGlanceDB", "JunkMateDB", "MailMateDB", "BagMateDB" }) do
        local db = name == "AuctionMateDB" and ns.db or _G[name]
        for _, field in ipairs({ "forgotten", "absent" }) do
            local when = type(db) == "table" and type(db[field]) == "table" and tonumber(db[field][key])
            if when and seen <= when then return true end
        end
    end
    return false
end

-- A character's full name, the one the game knows them by.
local function FullNameOf(key, record)
    if type(record.fullName) == "string" and record.fullName ~= "" then return record.fullName end
    for _, name in ipairs({ "AltGlanceDB", "MailMateDB" }) do
        local db = _G[name]
        local other = type(db) == "table" and type(db.chars) == "table" and db.chars[key]
        if type(other) == "table" and type(other.fullName) == "string" and other.fullName ~= "" then return other.fullName end
    end
end

-- Keeps the list to the characters you have: the game is asked who is on the
-- account (Roster.lua). A deleted one leaves every list at once, and what
-- is saved of them is erased a minute later. True when somebody went or came back.
function ns.CheckAccount()
    if not (ns.db and ns.SweepAccount) then return false end
    ns.db.absent = type(ns.db.absent) == "table" and ns.db.absent or {}
    ns.db.known = type(ns.db.known) == "table" and ns.db.known or {}
    ns.db.chars = type(ns.db.chars) == "table" and ns.db.chars or {}
    local people, mine = {}, nil
    local function Add(char, aside)
        if char.me then mine = char.full or mine return end
        -- Noted before full names were kept: the first name has to do.
        people[#people + 1] = { key = char.key, fullName = char.full or char.first, short = char.full == nil, seen = char.seen, keep = char.keep, aside = aside }
    end
    for _, char in ipairs(ns.MyCharacters()) do Add(char) end
    for _, char in ipairs(ns.MyCharacters(true)) do Add(char, true) end
    local changed, said = ns.SweepAccount(mine, people, ns.db.absent, ns.db.known)
    ns.db.accountCheck = said
    if #ns.EraseGone(ns.db, { "chars", "gifts" }) > 0 then changed = true end
    if changed and ns.ForgetBetter then ns.ForgetBetter() end
    return changed
end
function ns.CheckAccountSoon()
    if ns.AskAccount then ns.AskAccount(function() ns.Try("CheckAccount", ns.CheckAccount) end) end
end

-- Your characters on this realm and faction (the ones a bank alt can mail):
-- { { name, classFile, level, me } }, from AuctionMate's own list and
-- AltGlance's, if it's installed.
-- `absent`: the ones the game no longer knew instead (ns.CheckAccount).
function ns.MyCharacters(absent)
    local guid = UnitGUID and UnitGUID("player")
    local server = Usable(guid) and type(guid) == "string" and guid:match("^Player%-(%d+)%-") or nil
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    faction = Usable(faction) and faction or nil
    local found, list = {}, {}
    local function Add(key, record)
        if type(key) ~= "string" or type(record) ~= "table" or found[key] then return end
        if absent then
            if key == guid or not (type(ns.db.absent) == "table" and ns.db.absent[key]) then return end
        elseif Gone(key, record) then return end
        if server and key:match("^Player%-(%d+)%-") ~= server then return end
        if faction and record.faction and record.faction ~= faction then return end
        if type(record.name) ~= "string" or type(record.classFile) ~= "string" then return end
        found[key] = true
        list[#list + 1] = { key = key, name = record.name, first = record.name, classFile = record.classFile,
            level = tonumber(record.level) or 1, me = key == guid, gear = type(record.gear) == "table" and record.gear or nil,
            spec = type(record.spec) == "string" and record.spec or nil, specFrom = type(record.specFrom) == "string" and record.specFrom or nil,
            have = type(record.have) == "table" and record.have or nil, seen = tonumber(record.seen),
            full = FullNameOf(key, record), keep = record.keep }
        if key == guid and ns.MySpec then list[#list].spec = ns.MySpec() end
    end
    if ns.db and type(ns.db.chars) == "table" then for key, record in pairs(ns.db.chars) do Add(key, record) end end
    if type(AltGlanceDB) == "table" and type(AltGlanceDB.chars) == "table" then
        for key, record in pairs(AltGlanceDB.chars) do Add(key, record) end
    end
    -- Two with the same first name: both go by their full names, so a line
    -- says which one it means.
    local sharing = {}
    for _, char in ipairs(list) do sharing[char.name] = (sharing[char.name] or 0) + 1 end
    for _, char in ipairs(list) do
        local full = sharing[char.first] > 1 and char.full
        if type(full) == "string" and full ~= "" then char.name = full end
    end
    table.sort(list, function(a, b)
        if a.me ~= b.me then return a.me end
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    return list
end

-- An item's gear facts, or nil for anything that isn't gear.
local function GearFacts(itemID)
    if not (itemID and C_Item and C_Item.GetItemInfo) then return nil end
    local ok, name, _, _, _, minLevel, _, _, _, equipLoc, _, _, classID, subclassID = pcall(C_Item.GetItemInfo, itemID)
    if not (ok and name) or (classID ~= 2 and classID ~= 4) then return nil end
    if type(equipLoc) ~= "string" or equipLoc == "" or equipLoc:find("NON_EQUIP") then return nil end
    return { classID = classID, subclassID = subclassID, equipLoc = equipLoc, minLevel = minLevel }
end

local function Label(char)
    local label = char.me and "you" or char.name
    -- In the character's class colour.
    local colour = RAID_CLASS_COLORS and RAID_CLASS_COLORS[char.classFile]
    local code = colour and (colour.colorStr or (colour.r and ("ff%02x%02x%02x"):format(math.floor(colour.r * 255 + 0.5), math.floor(colour.g * 255 + 0.5), math.floor(colour.b * 255 + 0.5))))
    if type(code) == "string" then label = "|c" .. code .. label .. "|r" end
    return label
end

-- Tooltip lines for gear: who can use it now, what it would change for each
-- of them (a verdict on the right, the stats below, what it replaces), and
-- who can use it later. A line is { text, r, g, b } with, for two columns,
-- right = { text, r, g, b }. Nothing for anything that isn't gear, or with
-- fewer than two characters known.
function ns.UsableByLines(itemID, link)
    local facts = GearFacts(itemID)
    if not facts then return nil end
    local chars = ns.MyCharacters()
    if #chars < 2 then return nil end
    local now, later, laterAlts, compared, unknown, loading = {}, {}, {}, {}, {}, {}
    link = type(link) == "string" and link or ("item:" .. itemID)
    for _, char in ipairs(chars) do
        local from = ns.GearLevelFor(facts, char.classFile)
        local label = Label(char)
        if from and char.level >= from then
            now[#now + 1] = label
            -- Your other characters (the game already compares it with
            -- what you wear).
            if not char.me then
                local result = ns.GearCompare(link, facts.equipLoc, char.gear, char.classFile, char.spec)
                if result then compared[#compared + 1] = { label = label, result = result }
                elseif not char.gear then unknown[#unknown + 1] = label   -- worn gear not seen yet
                else
                    -- The game hasn't loaded what they wear (just after login).
                    loading[#loading + 1] = label
                    for _, slot in ipairs(SLOTS[facts.equipLoc] or {}) do
                        local id = type(char.gear[slot]) == "string" and tonumber(char.gear[slot]:match("item:(%d+)"))
                        if id and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
                    end
                end
            end
        elseif from then
            later[#later + 1] = ("%s at %d"):format(label, from)
            if not char.me then laterAlts[#laterAlts + 1] = later[#later] end
        end
    end
    -- For the auction window's one line (ShortUsable): every other character.
    local helps = { better = {}, worse = {}, unknown = unknown, later = laterAlts, loading = loading }
    for _, entry in ipairs(compared) do
        local verdict = entry.result.verdict
        local group = verdict == "better" and helps.better or helps.worse   -- "about the same" is no help either
        group[#group + 1] = entry.label
    end
    local lines = { helps = helps }
    if #now > 0 then lines[#lines + 1] = { "Usable by: " .. table.concat(now, ", "), 0.4, 1, 0.4 } end
    for i = 1, math.min(5, #compared) do
        local entry = compared[i]
        local verdict = ns.VERDICTS[entry.result.verdict]
        local path = entry.result.spec and ns.SpecWords(entry.result.spec)
        lines[#lines + 1] = { " " .. entry.label .. (path and ("|cff999999 as " .. path .. "|r") or ""), 1, 1, 1, right = verdict, who = entry.label }
        lines[#lines + 1] = { "    " .. ns.CompareText(entry.result), 1, 1, 1 }
        if entry.result.instead and not entry.result.empty then
            lines[#lines + 1] = { "    instead of " .. entry.result.instead, 0.6, 0.6, 0.6 }
        end
    end
    if #later > 0 then lines[#lines + 1] = { "Later: " .. table.concat(later, ", "), 1, 0.82, 0.3 } end
    if #now == 0 and #later == 0 then lines[#lines + 1] = { "None of your characters can use this", 0.6, 0.6, 0.6 } end
    if #unknown > 0 then
        lines[#lines + 1] = { "Log in once to compare: " .. table.concat(unknown, ", "), 0.6, 0.6, 0.6 }
    end
    return lines
end

-- The auction house window's version: one line with only the characters it
-- could help ("For you" says it for the one you're on). The full lines are
-- on tooltips everywhere else.
function ns.ShortUsable(lines)
    local helps = lines.helps
    if not helps then return lines end
    local parts = {}
    local function Add(words, names)
        if #names > 0 then parts[#parts + 1] = words .. table.concat(names, ", ") end
    end
    Add("Better for: ", helps.better)
    Add("Log in once to compare: ", helps.unknown)
    if #parts == 0 then Add("Later: ", helps.later) end
    if #parts > 0 then return { { table.concat(parts, "   "), 0.4, 1, 0.4 } } end
    if #(helps.loading or {}) > 0 then return { { "Checking your other characters...", 0.6, 0.6, 0.6 } } end
    if #helps.worse > 0 then return { { "No better for your other characters", 0.6, 0.6, 0.6 } } end
    for _, line in ipairs(lines) do
        if line[1]:find("^None of your characters") then return { line } end
    end
    return {}
end

-- What a piece of gear would change for the character you're on: a verdict,
-- the stats, what it takes the place of. Nil when it isn't gear, your class
-- never wears it, or the game hasn't loaded it.
-- `char` (from ns.MyCharacters): for that one of your characters instead.
function ns.ForYouLines(itemID, link, char)
    local facts = GearFacts(itemID)
    if not (facts and UnitClass) then return nil end
    local _, class = UnitClass("player")
    local level = tonumber(UnitLevel and UnitLevel("player")) or 1
    if char then class, level = char.classFile, char.level end
    local from = class and ns.GearLevelFor(facts, class)
    if not from then return nil end
    link = type(link) == "string" and link or ("item:" .. itemID)
    local gear, spec
    if char then gear, spec = char.gear or {}, char.spec else gear, spec = ns.WornGear() or {}, ns.MySpec and ns.MySpec() or nil end
    local result = ns.GearCompare(link, facts.equipLoc, gear, class, spec)
    if not result then return nil end
    local who = "For " .. (char and char.name or "you")
    local lines = {
        { from > level and ("%s, at level %d"):format(who, from) or who, 1, 0.82, 0.3, right = ns.VERDICTS[result.verdict] },
        { ns.CompareText(result), 1, 1, 1 },
    }
    if result.instead and not result.empty then lines[#lines + 1] = { "instead of " .. result.instead, 0.6, 0.6, 0.6 } end
    return lines
end

-- For the auction list: the names of your characters (you too) this would
-- be better for, or nil. Kept a little, as rows are drawn often.
local betterCache, betterWhen = {}, 0
function ns.BetterFor(itemID, link)
    local now = GetTime and GetTime() or 0
    if now - betterWhen > 30 then betterCache, betterWhen = {}, now end
    link = type(link) == "string" and link or (itemID and ("item:" .. itemID))
    if not link then return nil end
    if betterCache[link] ~= nil then return betterCache[link] or nil end
    local facts = GearFacts(itemID)
    local names = {}
    if facts then
        for _, char in ipairs(ns.MyCharacters()) do
            local from = ns.GearLevelFor(facts, char.classFile)
            if from and char.level >= from then
                local gear = char.me and ns.WornGear() or char.gear
                local result = ns.GearCompare(link, facts.equipLoc, gear, char.classFile, char.spec)
                if result and result.verdict == "better" then names[#names + 1] = char.me and "you" or char.name end
            end
        end
    end
    betterCache[link] = #names > 0 and names or false
    return #names > 0 and names or nil
end
-- The tooltip's "Usable by" lines, kept per item the way BetterFor is
-- (1.10.0; before, every tooltip show compared the item with each of your
-- characters' gear again). Dropped after 30 seconds, and at once when gear,
-- talents or a level change (ForgetBetter, RecordCharacter). An item the
-- game hasn't loaded yet isn't kept, so the next look can fill it in.
local usableCache, usableWhen = {}, 0
local function Loaded(itemID)
    if not (itemID and C_Item and C_Item.GetItemInfo) then return false end
    local ok, name = pcall(C_Item.GetItemInfo, itemID)
    return ok and name ~= nil
end
function ns.UsableByLinesKept(itemID, link)
    local now = GetTime and GetTime() or 0
    if now - usableWhen > 30 then usableCache, usableWhen = {}, now end
    local key = type(link) == "string" and link or (itemID and ("item:" .. itemID))
    if not key then return nil end
    local kept = usableCache[key]
    if kept ~= nil then return kept or nil end
    local lines = ns.UsableByLines(itemID, link)
    -- Somebody's gear still loading: asked again next time.
    if lines and lines.helps and #lines.helps.loading > 0 then return lines end
    if lines then usableCache[key] = lines
    elseif Loaded(itemID) then usableCache[key] = false end
    return lines
end

function ns.ForgetBetter() betterCache, betterWhen = {}, 0; usableCache, usableWhen = {}, 0 end

-- An item's quality (0 grey ... 3 blue, 4 purple), or 0 when the game
-- hasn't loaded it yet.
function ns.ItemQuality(item)
    if item == nil or not (C_Item and C_Item.GetItemInfo) then return 0 end
    local ok, _, _, quality = pcall(C_Item.GetItemInfo, item)
    return ok and type(quality) == "number" and quality or 0
end

-- Whether the only one you have is the one you're wearing.
function ns.OnlyWorn(item)
    if not (item and C_Item and C_Item.IsEquippedItem and C_Item.GetItemCount) then return false end
    local ok, worn = pcall(C_Item.IsEquippedItem, item)
    if not ok or not Usable(worn) or not worn then return false end
    local okCount, count = pcall(C_Item.GetItemCount, item)
    return okCount and Usable(count) and type(count) == "number" and count <= 1
end

-- The "Equipped" tooltips the game opens beside an item's own.
local function IsEquippedTip(tooltip)
    for _, main in ipairs({ GameTooltip or false, ItemRefTooltip or false }) do
        for _, side in ipairs(main and type(main.shoppingTooltips) == "table" and main.shoppingTooltips or {}) do
            if side == tooltip then return true end
        end
    end
    return false
end

-- The game's red on an item is about the character you're on. Shopping for
-- another one it's judged for them: the level by theirs, and the kind of
-- weapon or armour not at all (Upgrades offers only what their class can use,
-- and says to check they have trained it). `color`: { r, g, b }.
local function IsRed(c) return (tonumber(c.r) or 0) > 0.9 and (tonumber(c.g) or 1) < 0.25 and (tonumber(c.b) or 1) < 0.25 end
local WHITE, RED = { r = 1, g = 1, b = 1 }, { r = 1, g = 0.13, b = 0.13 }
function ns.PaintLine(itemID, text, color)
    local char = ns.H and ns.H.TipFor and ns.H.TipFor(itemID)
    if not char or type(text) ~= "string" or not Usable(color.r) then return color end
    local before = type(ITEM_MIN_LEVEL) == "string" and ITEM_MIN_LEVEL:match("^[^%%]+") or "Requires Level "
    if text:find(before, 1, true) == 1 then
        local level = tonumber(text:sub(#before + 1):match("%d+"))
        if level then return level > (tonumber(char.level) or 0) and RED or WHITE end
    end
    return IsRed(color) and WHITE or color
end

-- An item's tooltip opened by AuctionMate's window: the game's "Equipped"
-- one goes when it would cover the window, and what the item changes for you
-- is said in the tooltip itself.
local function HouseTip(tooltip, data)
    local H = ns.H
    if not (H and H.OwnTip and H.OwnTip(tooltip)) then return end
    local clear, char = H.KeepClear(), H.TipFor and H.TipFor(type(data) == "table" and Usable(data.id) and data.id or nil)
    if clear and not char then return end
    local itemID = type(data) == "table" and Usable(data.id) and data.id or nil
    local name = char and tooltip.GetName and tooltip:GetName()
    for index = 1, name and tooltip.NumLines and tonumber(tooltip:NumLines()) or 0 do
        for _, side in ipairs({ "TextLeft", "TextRight" }) do
            local words = _G[name .. side .. index]
            local text = words and words.GetText and words:GetText()
            if text and Usable(text) then
                local r, g, b = words:GetTextColor()
                if Usable(r) and type(r) == "number" then
                    local was = { r = r, g = g, b = b }
                    local now = ns.PaintLine(itemID, text, was)
                    if now ~= was then words:SetTextColor(now.r, now.g, now.b) end
                end
            end
        end
    end
    local link
    if tooltip.GetItem then
        local ok, _, itemLink = pcall(tooltip.GetItem, tooltip)
        if ok and Usable(itemLink) and type(itemLink) == "string" then link = itemLink end
    end
    -- A row of the Upgrades tab says what it gives and takes itself.
    for _, line in ipairs(itemID and not H.rowTip and ns.ForYouLines(itemID, link, char) or {}) do
        if line.right then
            tooltip:AddDoubleLine(line[1], line.right[1], line[2], line[3], line[4], line.right[2], line.right[3], line.right[4])
        else
            tooltip:AddLine(line[1], line[2], line[3], line[4], true)
        end
        H.compared = true
    end
end

-- The same for the strip along the bottom of the window (PadHints.lua):
-- better or worse for you, your plan, and which of your characters.
function ns.StripLines(tip, itemID, link)
    local function Add(lines)
        for _, line in ipairs(lines or {}) do
            if line.right then
                tip:AddDoubleLine(line[1], line.right[1], line[2], line[3], line[4], line.right[2], line.right[3], line.right[4])
            else
                tip:AddLine(line[1], line[2], line[3], line[4])
            end
        end
        return lines and lines[1] ~= nil
    end
    -- Shopping for another of your characters: only about them.
    local char = ns.H and ns.H.TipFor and ns.H.TipFor(itemID)
    -- (a row of the Upgrades tab says what it gives and takes itself).
    if not (ns.H and ns.H.rowTip) and Add(ns.ForYouLines(itemID, link, char)) and ns.H then ns.H.compared = true end
    if char then return end
    local _, words
    if ns.UpgradeTag then _, words = ns.UpgradeTag(itemID) end
    for line in tostring(words or ""):gmatch("[^\n]+") do tip:AddLine(line, 0.4, 0.8, 1) end
    if ns.db and ns.db.enabled and ns.db.usableBy ~= false then
        local lines = ns.UsableByLinesKept(itemID, link)
        if lines then
            Add(ns.ShortUsable(lines))
            if lines.helps and #lines.helps.loading > 0 and tip.Again then tip:Again() end
        end
    end
end

-- For GatherLog, which shows what an ore or herb is worth above its node:
-- the usual auction price of one, or nil when it was last seen over 30 days ago.
function AuctionMate_PriceOf(itemID)
    if not (ns.db and type(itemID) == "number") then return nil end
    local each, _, _, seen = ns.UsualPrice(itemID)
    if type(seen) == "number" and time() - seen > 30 * 86400 then return nil end
    return each
end

-- For SwiftQuest and JunkMate, whose lines on the same tooltip would say it
-- again, or say how to sell a thing you are about to buy.
function AuctionMate_SaysForYou(tooltip, link)
    local H = ns.H
    if not (H and H.OwnTip and H.OwnTip(tooltip)) or H.KeepClear() then return false end
    local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    return itemID ~= nil and ns.ForYouLines(itemID, link) ~= nil
end
local BUYING = { buy = true, lists = true, gear = true }
function AuctionMate_Buying(tooltip)
    local H = ns.H
    return H ~= nil and H.OwnTip ~= nil and H.OwnTip(tooltip) and BUYING[H.Current() or ""] or false
end

local function AddUsableBy(tooltip, data)
    -- Who could use what you're already wearing is no help, and long.
    if IsEquippedTip(tooltip) then return end
    -- Off (/auctionmate off) means off. Auctionator alone doesn't hide these:
    -- it says nothing about which of your characters can use an item.
    if not (ns.db and ns.db.enabled and ns.db.usableBy ~= false) then return end
    local itemID = type(data) == "table" and Usable(data.id) and data.id or nil
    -- The tooltip's own item, with its "of the Bear" stats if it has them.
    local link
    if tooltip.GetItem then
        local ok, _, itemLink = pcall(tooltip.GetItem, tooltip)
        if ok and Usable(itemLink) and type(itemLink) == "string" then link = itemLink end
    end
    -- Whether it meets your plan: SecondOpinion (0.10.0+) says so on every
    -- item tooltip itself; before that, AuctionMate does.
    if type(SecondOpinion_PlanMatch) ~= "function" then
        local _, words = ns.UpgradeTag and ns.UpgradeTag(itemID)
        if words and tooltip.AddLine then
            for line in tostring(words):gmatch("[^\n]+") do tooltip:AddLine(line, 0.4, 0.8, 1, true) end
        end
    end
    if not ns.db.usableByAll and not ns.atAuctionHouse and ns.ItemQuality(link or itemID) < 3 then
        -- What you're wearing isn't on offer to anyone.
        if ns.OnlyWorn(link or itemID) then return end
        -- Green and white gear drops all the time: one short line at most,
        -- naming only your other characters it's better for.
        local names = ns.BetterFor(itemID, link)
        local others = {}
        for _, name in ipairs(names or {}) do
            if name ~= "you" then others[#others + 1] = name end
        end
        if #others > 0 and tooltip.AddLine then
            tooltip:AddLine("Upgrade for " .. table.concat(others, ", "), 0.4, 1, 0.4, true)
        end
        return
    end
    local lines = ns.UsableByLinesKept(itemID, link)
    if not lines or not tooltip.AddLine then return end
    if ns.H and ns.H.OwnTip and ns.H.OwnTip(tooltip) then lines = ns.ShortUsable(lines) end
    for _, line in ipairs(lines) do
        local right = line.right
        if right and tooltip.AddDoubleLine then
            tooltip:AddDoubleLine(line[1], right[1], line[2], line[3], line[4], right[2], right[3], right[4])
        elseif right then
            tooltip:AddLine(line[1] .. ": " .. right[1], right[2], right[3], right[4], true)
        else
            tooltip:AddLine(line[1], line[2], line[3], line[4], true)
        end
    end
end

ns.AddUsableBy = AddUsableBy   -- for the tests

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
pcall(events.RegisterEvent, events, "AUCTION_HOUSE_SHOW")
pcall(events.RegisterEvent, events, "AUCTION_HOUSE_CLOSED")
for _, event in ipairs({ "TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "CHARACTER_POINTS_CHANGED" }) do
    pcall(events.RegisterEvent, events, event)
end
local specSoon = false
local gearSoon = false
events:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" and name == addonName then
        local newInstall = AuctionMateDB == nil
        AuctionMateDB = AuctionMateDB or {}
        ns.db = AuctionMateDB
        ns.db.debugLog, ns.db.debugState = nil, nil   -- left by the test versions
        for key, value in pairs(DEFAULTS) do
            if ns.db[key] == nil then ns.db[key] = value end
        end
        if ns.db.welcomed == nil then ns.db.welcomed = not newInstall end
        -- The window's tips (PadHints.lua): by themselves for a new player only.
        if type(ns.db.firstTips) ~= "table" then ns.db.firstTips = { on = newInstall, seen = {} } end
        if type(ns.db.firstTips.seen) ~= "table" then ns.db.firstTips.seen = {} end
    elseif event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_CLOSED" then
        -- Shopping: the full "Usable by" lines on all gear.
        ns.atAuctionHouse = event == "AUCTION_HOUSE_SHOW"
        if ns.atAuctionHouse then ns.CheckAccountSoon() end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        -- Several slots change at once (a gear set): one look after.
        if not gearSoon and C_Timer and C_Timer.After then
            gearSoon = true
            C_Timer.After(1, function() gearSoon = false; ns.ForgetBetter(); if ns.ForgetUpgrades then ns.ForgetUpgrades() end; ns.Try("RecordCharacter", ns.RecordCharacter) end)
        end
    elseif event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED"
            or event == "CHARACTER_POINTS_CHANGED" then
        -- A new point or another talent set: the path may have changed.
        if ns.ForgetSpec then ns.ForgetSpec() end
        if not specSoon and C_Timer and C_Timer.After then
            specSoon = true
            C_Timer.After(1, function()
                specSoon = false
                if ns.ForgetSpec then ns.ForgetSpec() end
                ns.ForgetBetter()
                ns.Try("RecordCharacter", ns.RecordCharacter)
                if ns.ForgetUpgrades then ns.ForgetUpgrades() end
            end)
        end
    elseif event == "PLAYER_LEVEL_UP" then
        -- The new level shows a moment later.
        C_Timer.After(1, function() ns.Try("RecordCharacter", ns.RecordCharacter) end)
    elseif event == "PLAYER_LOGIN" then
        ns.Try("PruneHistory", ns.PruneHistory)
        if C_Timer and C_Timer.After then
            C_Timer.After(10, ns.CheckAccountSoon)
            -- Again once everything has loaded: hit and such can read 0 at first.
            C_Timer.After(10, function() ns.Try("RecordCharacter", ns.RecordCharacter) end)
        end
        ns.Try("RecordCharacter", ns.RecordCharacter)
        if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
                and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
            TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
                ns.Try("HouseTip", HouseTip, tooltip, data)
                ns.Try("PriceLine", ns.AddPriceLine, tooltip, data)
                ns.Try("UsableBy", AddUsableBy, tooltip, data)
            end)
        end
        if not ns.db.welcomed then
            ns.db.welcomed = true
            if ns.AuctionatorLoaded() then
                ns.Print("Auctionator is installed, so AuctionMate stays out of its way. Type /auctionmate for settings.")
            else
                ns.Print("Suggests a price for what you sell at the auction house, just under the lowest listing. Type /auctionmate for settings.")
            end
        end
    end
end)

SLASH_AUCTIONMATE1 = "/auctionmate"
SlashCmdList.AUCTIONMATE = function(message)
    local command = (message or ""):lower():match("^%s*(%S*)")
    if command == "" or command == "options" then
        ns.OpenOptions()
    elseif command == "on" or command == "off" then
        ns.db.enabled = command == "on"
        ns.Print(ns.db.enabled and "On: it suggests prices for what you sell, and shows your shopping lists, your auctions and crafting costs."
            or "Off: no pricing, shopping lists, auction checks, crafting costs or tooltip lines until /auctionmate on.")
    elseif command == "undercut" then
        ns.NextUndercut()
        ns.Print("Suggests " .. ns.UndercutText() .. " listing.")
    elseif command == "tooltip" or command == "prices" then
        ns.db.priceTooltip = ns.db.priceTooltip == false
        ns.Print(ns.db.priceTooltip and "Item tooltips show the auction price (when JunkMate or Auctionator doesn't already)."
            or "No auction price on item tooltips.")
    elseif command == "warn" then
        ns.db.warn = not ns.db.warn
        ns.Print(ns.db.warn and "Warns when a price is far below the usual." or "No more warnings about low prices.")
    elseif command == "craft" then
        ns.db.craft = not ns.db.craft
        ns.Print(ns.db.craft and "Shows cost and profit beside the profession window." or "No cost and profit beside the profession window.")
        if ns.RefreshCraft then ns.Try("RefreshCraft", ns.RefreshCraft) end
    elseif command == "scan" then
        if (message or ""):lower():find("auto", 1, true) then
            ns.db.scan = not ns.db.scan
            ns.Print(ns.JunkMateLoaded() and "JunkMate is installed and does the reading, so this setting waits until it isn't."
                or (ns.db.scan and "Reads the whole auction house when it opens." or "Only notes the prices of what you search for."))
        elseif not ns.AuctionOpen() then
            ns.Print("Open the auction house first, then /auctionmate scan reads it.")
        else
            ns.ReadNow()
        end
    elseif command == "mine" or command == "check" then
        if ns.H.Current() then ns.H.ShowTab("mine") else ns.ShowMine(true) end
        ns.CheckAuctions()
    elseif command == "window" then
        ns.db.house = ns.db.house == false
        ns.Print(ns.db.house and "AuctionMate's own auction house window is on." or "The game's auction house window is back, with AuctionMate's panels beside it.")
        if ns.AuctionOpen() then
            if ns.db.house then ns.H.UseGame(false) else ns.H.UseGame(true) end
        end
    elseif command == "upgrades" or command == "gear" then
        if ns.H.Current() then ns.H.ShowTab("gear") else ns.Print("At the auction house, the Upgrades tab lists the best buy for each slot, for your talents and your gold.") end
    elseif command == "lists" or command == "list" or command == "shop" then
        if ns.H.Current() then ns.H.ShowTab("lists") else ns.ShowShopping() end
    elseif command == "debug" then
        local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"
        local items = 0
        for itemID in pairs(History()) do if type(itemID) == "number" then items = items + 1 end end
        ns.Print(("version %s; %s; undercut %s; warn %s; Auctionator %s; JunkMate prices %s; %d items remembered on %s; sell window API %s."):format(
            tostring(version), ns.db.enabled and "on" or "off", tostring(ns.db.undercut), ns.db.warn and "on" or "off",
            ns.AuctionatorLoaded() and "installed" or "not installed", type(JunkMateDB) == "table" and "available" or "not available",
            items, ns.RealmKey(), (C_AuctionHouse and C_AuctionHouse.GetCommoditySearchResultInfo) and "found" or "missing"))
        ns.Print(("craft panel %s; profession API %s; full read %s."):format(ns.db.craft and "on" or "off",
            (C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic) and "modern" or (GetTradeSkillSelectionIndex and "classic" or "none"),
            ns.JunkMateLoaded() and "left to JunkMate" or (ns.db.scan and "on" or "off")))
        ns.Print(ns.H.Info())
        for _, entry in ipairs(type(ns.db.blocked) == "table" and ns.db.blocked or {}) do
            ns.Print("blocked: " .. table.concat({ tostring(entry[1]), tostring(entry[2]), tostring(entry[3]), tostring(entry[4]) }, ", "))
        end
    else
        ns.Print("/auctionmate - settings")
        ns.Print("/auctionmate on, off - all of AuctionMate: pricing, shopping lists, your auctions, crafting costs, tooltip lines")
        ns.Print("/auctionmate undercut - 1 copper under, 5% under, or the same as the lowest listing")
        ns.Print("/auctionmate tooltip - the auction price on item tooltips, on or off")
        ns.Print("/auctionmate warn - the warning about prices far below the usual, on or off")
        ns.Print("/auctionmate craft - cost and profit beside the profession window, on or off")
        ns.Print("/auctionmate check - your auctions, and which are undercut (at the auction house)")
        ns.Print("/auctionmate window - AuctionMate's own auction house window, or the game's")
        ns.Print("/auctionmate lists - your shopping lists (they also open with the auction house)")
        ns.Print("/auctionmate upgrades - the best gear to buy for each slot, for your talents and gold; what your SecondOpinion plan wants comes first")
        ns.Print("/auctionmate scan - read the open auction house's prices now (once every 15 minutes)")
        ns.Print("/auctionmate scan auto - read it every time it opens, on or off")
        ns.Print("/auctionmate errors - errors AuctionMate noted (errors copy: for a bug report)")
        ns.Print("/auctionmate debug - version and key facts, for a bug report at " .. ns.ISSUES)
    end
end

function AuctionMate_OnAddonCompartmentClick()
    ns.OpenOptions()
end
