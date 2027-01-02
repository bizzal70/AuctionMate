local addonName, ns = ...

-- Where AuctionMate's prices come from, besides what you sell:
--  * every search you make at the auction house (the lowest price of each
--    result is noted as that day's price);
--  * a full read of every listing when the auction house opens (the game
--    allows one every 15 minutes), but only when JunkMate isn't installed:
--    JunkMate does that read already, and AuctionMate uses its prices, so
--    the two never share the game's limit.
-- Searches go into the same 14-day history as the sell window's look-ups
-- (Core.lua, ns.NotePrice); a full read is kept as one dated price per
-- item (Core.lua, ns.StoreFullRead), used for 30 days.

local SCAN_WAIT = 15 * 60
local BUDGET_MS = 6        -- reading listings stops for the frame after this long
local scanning, reading, quietRead = false, false, false
ns.scan = { reading = false, done = 0, total = nil, finished = nil, items = nil }

local function Usable(value) return ns.Usable(value) end

function ns.JunkMateLoaded()
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "JunkMate")
        if ok then return loaded and true or false end
    end
    return type(JunkMateDB) == "table"
end

-- The lowest price each in a set of { itemID, each } notes.
local function NoteAll(low)
    local count = 0
    for itemID, each in pairs(low) do
        ns.NotePrice(itemID, math.floor(each + 0.5))
        count = count + 1
    end
    return count
end

local function Lower(low, itemID, each)
    if not itemID or type(each) ~= "number" or each <= 0 then return end
    if not low[itemID] or each < low[itemID] then low[itemID] = each end
end

-- Searches: each result's lowest price. `added`: only a new page of
-- results (the game's list of them), else every result of the search.
function ns.NoteBrowse(added)
    if not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return 0 end
    local low = {}
    for _, result in ipairs(type(added) == "table" and added or C_AuctionHouse.GetBrowseResults() or {}) do
        local key, price = result.itemKey, result.minPrice
        if type(key) == "table" and Usable(key.itemID) and Usable(price) then Lower(low, key.itemID, price) end
    end
    return NoteAll(low)
end

-- The full read: listing count is the 3rd value, the buyout the 10th, the
-- item ID the 17th; the game counts listings from 0.
local function Clock()
    return debugprofilestop and debugprofilestop() or (GetTime and GetTime() * 1000) or 0
end

local function ReadReplicate(part)
    local total = C_AuctionHouse.GetNumReplicateItems()
    if type(total) ~= "number" then scanning, reading = false, false; ns.scan.reading = false; return end
    local low, index = {}, 0
    ns.scan.reading, ns.scan.done, ns.scan.total = true, 0, total
    local get = C_AuctionHouse.GetReplicateItemInfo
    local function Step()
        local started = Clock()
        while index < total do
            -- count is the 3rd value, the buyout the 10th, the item ID the 17th.
            local ok, _, _, count, quality, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(get, index)
            if ok and type(count) == "number" and count > 0 and type(buyout) == "number" and buyout > 0
                    and type(itemID) == "number" and Usable(count) and Usable(buyout) then
                local each = buyout / count
                Lower(low, itemID, each)
                local version = ns.ListingVersion(index, itemID, quality)
                if version then Lower(low, version, each) end
            end
            index = index + 1
            if index % 50 == 0 and Clock() - started > BUDGET_MS then break end
        end
        -- More came while it was reading: on to those too. Less: the game
        -- took the list away (the auction house was closed).
        local there = C_AuctionHouse.GetNumReplicateItems()
        if Usable(there) and type(there) == "number" then
            if there > total then total = there elseif there < total then part, total = true, math.min(total, index) end
        end
        ns.scan.done, ns.scan.total = index, total
        if index < total then
            C_Timer.After(0, Step)
        else
            scanning, reading = false, false
            ns.scan.reading, ns.scan.finished = false, time()
            -- One latest price per item, and when the read was: the saved
            -- data stays small, and old prices can say how old they are.
            local count, short = ns.StoreFullRead(low, part)
            ns.scan.items = count
            if not quietRead then
                ns.Print(short and ("Auction prices read: only %d items this time, so prices that looked higher were left as they were."):format(count)
                    or ("Auction prices read: %d items."):format(count))
            end
            quietRead = false
        end
    end
    Step()
end

-- The game may send the list in parts, and says so after the first. Read once
-- no more has come for two seconds; after half a minute, what there is.
local LOOK_EVERY, STILL, LOOKS = 0.5, 4, 60
local arrived = false        -- the game said something changed since the last look
local function WaitForAll()
    local last, still, looks = -1, 0, 0
    local function Done(part)
        if not ns.Try("ReadReplicate", ReadReplicate, part) then scanning, reading = false, false; ns.scan.reading = false end
    end
    local function Look()
        local total = C_AuctionHouse.GetNumReplicateItems()
        total = Usable(total) and type(total) == "number" and total or 0
        looks = looks + 1
        if total < last then
            -- Taken away before it was read: nothing to go by.
            scanning, reading = false, false
            ns.scan.reading = false
            return
        end
        still = (total == last and not arrived) and still + 1 or 0
        last, arrived = total, false
        if still >= STILL and (total > 0 or looks >= LOOKS / 3) then Done(false)
        elseif looks >= LOOKS then Done(true)
        else C_Timer.After(LOOK_EVERY, Look) end
    end
    Look()
end

-- The line in the window's header: how the full read of the auction house
-- is going (JunkMate's when it's installed, else AuctionMate's own), or
-- how long ago prices were last read; nil when there's nothing to say.
local function Ago(when)
    local minutes = math.floor((time() - when) / 60)
    if minutes < 1 then return "just now" end
    if minutes < 60 then return minutes .. " min ago" end
    local hours = math.floor(minutes / 60)
    if hours < 24 then return hours .. " h ago" end
    local days = math.floor(hours / 24)
    return days == 1 and "1 day ago" or days .. " days ago"
end

-- Everything the status needs: who reads (JunkMate or AuctionMate), whether
-- a read is going and how far, when the last one was, and how long until
-- the game allows the next.
function ns.PriceState()
    local state = { source = "AuctionMate", auto = ns.db and ns.db.scan and true or false }
    local scan, lastStart = ns.scan, ns.db and ns.db.lastScan
    if ns.JunkMateLoaded() then
        state.source = "JunkMate"
        scan = type(JunkMateScan) == "table" and JunkMateScan or {}
        local store = type(JunkMateDB) == "table" and type(JunkMateDB.auction) == "table" and JunkMateDB.auction[ns.RealmKey()]
        lastStart = type(store) == "table" and store.lastScan or nil
        state.auto = not (type(JunkMateDB) == "table" and JunkMateDB.auctionScan == false)
    end
    state.canRead = C_AuctionHouse and C_AuctionHouse.ReplicateItems and true or false
    state.reading = scan.reading and true or false
    state.done, state.total, state.items = scan.done, scan.total, scan.items
    state.finished = scan.finished or lastStart
    local started = lastStart or scan.finished
    -- Waiting for the game's list of every listing: until it's here the
    -- auction house is slow to take anything else.
    state.fetching = state.reading and type(state.total) ~= "number"
        and type(started) == "number" and time() - started < 35 or false
    state.nextIn = type(started) == "number" and math.max(0, started + SCAN_WAIT - time()) or 0
    return state
end

-- The short line in the window's header, and its colour.
function ns.ScanStatus()
    local state = ns.PriceState()
    if state.reading then
        if type(state.total) == "number" and state.total > 0 then
            return ("Reading prices %d%%"):format(math.floor((state.done or 0) / state.total * 100)), 1, 0.82, 0
        end
        return "Reading prices...", 1, 0.82, 0
    end
    if not state.canRead then return "Prices from searches", 0.7, 0.7, 0.7 end
    if type(state.finished) ~= "number" then return "No prices read yet", 0.7, 0.7, 0.7 end
    if state.nextIn > 0 then return "Prices up to date", 0.4, 0.9, 0.4 end
    return "Prices from " .. Ago(state.finished), 0.75, 0.75, 0.75
end

-- Whether a click on the status can start a read right now.
function ns.CanReadNow()
    local state = ns.PriceState()
    return state.canRead and not state.reading and state.nextIn == 0 and ns.AuctionOpen and ns.AuctionOpen() or false
end

-- The whole story, for the status's tooltip: { text, r, g, b } lines.
function ns.ScanTooltipLines()
    local state, lines = ns.PriceState(), {}
    local function Add(text, r, g, b) lines[#lines + 1] = { text, r or 0.85, g or 0.85, b or 0.85 } end
    if state.reading then
        if type(state.total) == "number" and state.total > 0 then
            Add(("Reading every listing now: %d of %d (%d%%)."):format(state.done or 0, state.total,
                math.floor((state.done or 0) / state.total * 100)), 1, 0.82, 0)
        else
            Add("Asking the auction house for every listing...", 1, 0.82, 0)
        end
        Add("It reads a little each frame, so keep browsing as usual.")
    elseif type(state.finished) == "number" then
        Add(("Last full read: %s%s."):format(Ago(state.finished),
            type(state.items) == "number" and (", %d items"):format(state.items) or ""))
    else
        Add("No full read of the auction house yet.")
    end
    if not state.canRead then
        Add("This auction house can't be read all at once, so prices come from what you search for.")
    elseif not state.auto then
        Add(state.source == "JunkMate" and "Automatic reads are off in JunkMate's options." or
            "Automatic reads are off (Esc > Options > AddOns > AuctionMate).", 1, 0.5, 0.5)
    elseif not state.reading then
        if state.nextIn > 0 then
            Add(("Next read: by itself in %d min if the auction house is open, or when you next open it (the game allows one every 15 minutes)."):format(math.ceil(state.nextIn / 60)))
        elseif ns.AuctionOpen and ns.AuctionOpen() then
            Add("Next read: starting in a moment.")
        else
            Add("Next read: as soon as you open the auction house.")
        end
    end
    Add("Searching for something updates its price right away.")
    if state.source == "JunkMate" then Add("JunkMate does the reading; AuctionMate uses its prices.", 0.6, 0.6, 0.6) end
    if ns.CanReadNow() then Add("Click to read now.", 0.4, 0.9, 0.4) end
    return lines
end

-- A click on the status: read now (JunkMate's read when it's installed).
function ns.ReadNow()
    if ns.JunkMateLoaded() then
        if type(JunkMateScan) == "table" and type(JunkMateScan.Read) == "function" then return pcall(JunkMateScan.Read) end
        ns.Print("Type /junkmate scan to read the auction house now (needs JunkMate 0.23.5 or later for this button).")
        return false
    end
    return ns.ScanAuctions(true)
end

-- Whether AuctionMate reads the whole auction house itself.
function ns.ScansItself()
    return ns.Active() and ns.db.scan and not ns.JunkMateLoaded()
end

function ns.ScanAuctions(asked, quiet)
    if ns.JunkMateLoaded() then
        if asked then ns.Print("JunkMate is installed and reads the auction house when it opens; AuctionMate uses its prices.") end
        return false
    end
    if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems and C_AuctionHouse.GetNumReplicateItems) then
        if asked then ns.Print("This auction house can't be read all at once; AuctionMate notes the prices of what you search for instead.") end
        return false
    end
    if scanning and time() - (ns.db.lastScan or 0) > 120 then scanning = false end
    local wait = (ns.db.lastScan or 0) + SCAN_WAIT - time()
    if scanning or wait > 0 then
        if asked then
            ns.Print(scanning and "Already reading the auction house." or
                ("The game allows one full read every 15 minutes; the next in %d min. Searches still update prices."):format(math.ceil(wait / 60)))
        end
        return false
    end
    if not pcall(C_AuctionHouse.ReplicateItems) then
        ns.Print("The auction house didn't answer; searches still update prices.")
        return false
    end
    ns.db.lastScan, scanning = time(), true
    ns.scan.reading, ns.scan.done, ns.scan.total = true, 0, nil
    quietRead = quiet and true or false
    if not quiet then ns.Print("Reading auction prices...") end
    return true
end

-- While the auction house stays open, read it again as soon as the game
-- allows, quietly: prices never go stale while you shop.
local reread = CreateFrame("Frame")
reread:Hide()
ns.rereadFrame = reread
do
    local waited = 0
    reread:SetScript("OnUpdate", function(_, elapsed)
        waited = waited + elapsed
        if waited < 5 then return end
        waited = 0
        if ns.ScansItself() and ns.AuctionOpen and ns.AuctionOpen() then ns.Try("ScanAuctions", ns.ScanAuctions, false, true) end
    end)
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE",
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, added)
    if not ns.Active() then return end
    if event == "AUCTION_HOUSE_SHOW" then
        reread:Show()
        if ns.ScansItself() then C_Timer.After(1, function() ns.Try("ScanAuctions", ns.ScanAuctions) end) end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        reread:Hide()
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        -- The game can say this more than once for one read: read it once,
        -- when all of it is there.
        arrived = true
        if scanning and not reading then
            reading = true
            if not ns.Try("WaitForAll", WaitForAll) then scanning, reading = false, false; ns.scan.reading = false end
        end
    elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        ns.Try("NoteBrowse", ns.NoteBrowse, added)
    else
        ns.Try("NoteBrowse", ns.NoteBrowse)
    end
end)
