local addonName, ns = ...

-- Where AuctionMate's prices come from, besides what you sell:
--  * every search you make at the auction house (the lowest price of each
--    result is noted as that day's price);
--  * a full read of every listing when the auction house opens (the game
--    allows one every 15 minutes), but only when JunkMate isn't installed:
--    JunkMate does that read already, and AuctionMate uses its prices, so
--    the two never share the game's limit.
-- Everything goes into the same 14-day history as the sell window's
-- look-ups (Core.lua, ns.NotePrice).

local SCAN_WAIT = 15 * 60
local BUDGET_MS = 6        -- reading listings stops for the frame after this long
local scanning, reading = false, false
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
    if type(itemID) ~= "number" or type(each) ~= "number" or each <= 0 then return end
    if not low[itemID] or each < low[itemID] then low[itemID] = each end
end

-- Searches: each result's lowest price.
function ns.NoteBrowse()
    if not (C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return 0 end
    local low = {}
    for _, result in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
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

local function ReadReplicate()
    local total = C_AuctionHouse.GetNumReplicateItems()
    if type(total) ~= "number" then scanning, reading = false, false; ns.scan.reading = false; return end
    local low, index = {}, 0
    ns.scan.reading, ns.scan.done, ns.scan.total = true, 0, total
    local get = C_AuctionHouse.GetReplicateItemInfo
    local function Step()
        local started = Clock()
        while index < total do
            -- count is the 3rd value, the buyout the 10th, the item ID the 17th.
            local ok, _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(get, index)
            if ok and type(count) == "number" and count > 0 and type(buyout) == "number" and buyout > 0
                    and type(itemID) == "number" and Usable(count) and Usable(buyout) then
                local each = buyout / count
                if not low[itemID] or each < low[itemID] then low[itemID] = each end
            end
            index = index + 1
            if index % 50 == 0 and Clock() - started > BUDGET_MS then break end
        end
        ns.scan.done = index
        if index < total then
            C_Timer.After(0, Step)
        else
            scanning, reading = false, false
            ns.scan.reading, ns.scan.finished = false, time()
            -- One latest price per item: the saved data stays small.
            local latest, count = ns.LatestStore(), 0
            for itemID, each in pairs(low) do
                latest[itemID] = math.floor(each + 0.5)
                count = count + 1
            end
            ns.Print(("Auction prices read: %d items."):format(count))
        end
    end
    Step()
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
    return math.floor(hours / 24) .. " days ago"
end

function ns.ScanStatus()
    local scan = ns.scan
    local lastStart = ns.db and ns.db.lastScan
    if ns.JunkMateLoaded() then
        scan = type(JunkMateScan) == "table" and JunkMateScan or {}
        local store = type(JunkMateDB) == "table" and type(JunkMateDB.auction) == "table" and JunkMateDB.auction[ns.RealmKey()]
        lastStart = type(store) == "table" and store.lastScan or nil
    end
    if scan.reading then
        if type(scan.total) == "number" and scan.total > 0 then
            return ("Reading prices... %d%%"):format(math.floor((scan.done or 0) / scan.total * 100))
        end
        return "Reading prices..."
    end
    local when = scan.finished or lastStart
    if type(when) == "number" then return "Prices read " .. Ago(when) end
    return nil
end

-- Whether AuctionMate reads the whole auction house itself.
function ns.ScansItself()
    return ns.Active() and ns.db.scan and not ns.JunkMateLoaded()
end

function ns.ScanAuctions(asked)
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
    ns.Print("Reading auction prices...")
    return true
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "REPLICATE_ITEM_LIST_UPDATE",
        "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if not ns.Active() then return end
    if event == "AUCTION_HOUSE_SHOW" then
        if ns.ScansItself() then C_Timer.After(1, function() pcall(ns.ScanAuctions) end) end
    elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
        -- The game can say this more than once for one read: read it once.
        if scanning and not reading then
            reading = true
            if not pcall(ReadReplicate) then scanning, reading = false, false; ns.scan.reading = false end
        end
    else
        pcall(ns.NoteBrowse)
    end
end)
