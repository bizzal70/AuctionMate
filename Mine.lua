local addonName, ns = ...

-- Your auctions, and which have been undercut. At the auction house the
-- "Your auctions" panel lists what you have up; Check looks up each item's
-- current listings, one search at a time (the game limits how fast
-- searches go), and marks each auction as still the lowest or undercut,
-- by how much. Cancel takes an auction down: press it twice, since the
-- deposit is lost. Cancelling happens in the click itself, as the game
-- only allows it from a real button press.

local WIDTH, ROW_HEIGHT, ROWS = 400, 20, 12
local WAIT = 4               -- seconds to wait for one look-up's answer
local ARM_TIME = 4

local panel, rows, status, checkButton
local offset = 0
local auctions = {}          -- { auctionID, itemID, itemKey, name, quantity, price (each), sold }
local results = {}           -- itemID -> { lowest = copper each not yours, or false when none }
local queue, waitingFor, waitingSince = {}, nil, nil
local waitingEntry          -- the queue's entry for waitingFor
local checkPending = false   -- Check was pressed: look up what arrives later too
local armedID, armedAt

local function Usable(value) return ns.Usable(value) end

local function Sorts()
    if Enum and Enum.AuctionHouseSortOrder then
        return { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }
    end
    return {}
end

----------------------------------------------------------------------------
-- Reading your auctions and the competition
----------------------------------------------------------------------------

local namesAsked = false     -- looking again for names that weren't loaded
function ns.ReadOwned()
    auctions = {}
    local api = C_AuctionHouse
    if not (api and api.GetNumOwnedAuctions and api.GetOwnedAuctionInfo) then return auctions end
    local ok, count = pcall(api.GetNumOwnedAuctions)
    local sold = Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold or 1
    for i = 1, (ok and tonumber(count) or 0) do
        local okInfo, info = pcall(api.GetOwnedAuctionInfo, i)
        if okInfo and type(info) == "table" and type(info.itemKey) == "table" and Usable(info.itemKey.itemID) then
            local itemID = info.itemKey.itemID
            local name = info.itemLink and info.itemLink:match("%[(.-)%]")
            if name == "" then name = nil end   -- the game hasn't loaded it yet
            if not name and C_Item and C_Item.GetItemNameByID then
                local okName, found = pcall(C_Item.GetItemNameByID, itemID)
                name = okName and found ~= "" and found or nil
            end
            -- The auction house's own name for it (asking also loads it).
            if not name and api.GetItemKeyInfo then
                local okKey, key = pcall(api.GetItemKeyInfo, info.itemKey)
                name = okKey and type(key) == "table" and key.itemName ~= "" and key.itemName or nil
            end
            if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
            if not name and not namesAsked and C_Timer and C_Timer.After then
                namesAsked = true
                C_Timer.After(1, function()
                    ns.Try("ReadOwned", ns.ReadOwned)
                    ns.Try("RefreshMine", ns.RefreshMine)
                    namesAsked = false
                end)
            end
            auctions[#auctions + 1] = {
                auctionID = info.auctionID, itemID = itemID, itemKey = info.itemKey,
                name = name or "Loading...", quantity = tonumber(info.quantity) or 1,
                -- The buyout per item (for stackable goods the game gives it per item).
                price = tonumber(info.buyoutAmount), sold = info.status == sold,
            }
        end
    end
    return auctions
end

-- The lowest current listing of an item that isn't yours, from the
-- game's answer: copper each, or false when only yours (or none) are up.
function ns.ReadCompetition(itemID, itemKey)
    local api, lowest = C_AuctionHouse, nil
    local okCount, count = pcall(api.GetNumCommoditySearchResults, itemID)
    if okCount and tonumber(count) and count > 0 then
        for i = 1, math.min(count, 50) do
            local ok, info = pcall(api.GetCommoditySearchResultInfo, itemID, i)
            if ok and type(info) == "table" and not info.containsOwnerItem and tonumber(info.unitPrice) then
                if not lowest or info.unitPrice < lowest then lowest = info.unitPrice end
            end
        end
    end
    if itemKey and api.GetNumItemSearchResults then
        local okItems, itemCount = pcall(api.GetNumItemSearchResults, itemKey)
        for i = 1, math.min(okItems and tonumber(itemCount) or 0, 50) do
            local ok, info = pcall(api.GetItemSearchResultInfo, itemKey, i)
            local each = ok and type(info) == "table" and not info.containsOwnerItem and tonumber(info.buyoutAmount)
            if each and each > 0 and (not lowest or each < lowest) then lowest = each end
        end
    end
    return lowest or false
end

-- An auction's state: "sold", "checking", "lowest", "undercut" (and by how
-- much each), "alone" (no one else selling) or "unknown".
function ns.AuctionState(auction)
    if auction.sold then return "sold" end
    local result = results[auction.itemID]
    if result == nil then return (waitingFor == auction.itemID or ns.Queued(auction.itemID)) and "checking" or "unknown" end
    if result.failed then return "unknown" end
    if result.lowest == false then return "alone" end
    if auction.price and result.lowest < auction.price then return "undercut", auction.price - result.lowest end
    return "lowest"
end

function ns.Queued(itemID)
    for _, entry in ipairs(queue) do if entry.itemID == itemID then return true end end
    return false
end

-- The next look-up, when the game is ready for one.
local function Pump()
    if waitingFor then
        if time() - waitingSince < (waitingEntry and waitingEntry.unsent and 1 or WAIT) then return end
        -- Asked once more, after the others, before giving up on it.
        if waitingEntry and not waitingEntry.again then
            waitingEntry.again = true
            queue[#queue + 1] = waitingEntry
        else
            results[waitingFor] = results[waitingFor] or { failed = true, lowest = nil }
        end
        waitingFor, waitingEntry = nil, nil
    end
    local api = C_AuctionHouse
    if #queue == 0 then return end
    if api.IsThrottledMessageSystemReady then
        local ok, ready = pcall(api.IsThrottledMessageSystemReady)
        if ok and ready == false then return end
    end
    -- The game ignores a look-up for an item whose details it hasn't loaded.
    local first = queue[1]
    if api.GetItemKeyInfo then
        local ok, key = pcall(api.GetItemKeyInfo, first.itemKey)
        if ok and key == nil then
            first.infoAsked = first.infoAsked or time()
            if time() - first.infoAsked < WAIT then return end
        end
    end
    local entry = table.remove(queue, 1)
    local before = ns.H and ns.H.sentCount
    if pcall(api.SendSearchQuery, entry.itemKey, Sorts(), true) then
        entry.unsent = before ~= nil and ns.H.sentCount == before
        waitingFor, waitingSince, waitingEntry = entry.itemID, time(), entry
    end
end

function ns.PumpChecks() Pump() end
function ns.Auctions() return auctions end
-- Whether the game has told, this visit, what is up; taken as told after a
-- while, so nothing says "Loading" for good.
local ownedKnown = false
function ns.OwnedKnown() return ownedKnown end
function ns.AskOwned()
    if C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions and ns.AuctionOpen() then
        if not ownedKnown and C_Timer and C_Timer.After then
            C_Timer.After(6, function()
                if ownedKnown or not ns.AuctionOpen() then return end
                ownedKnown = true
                if ns.H then ns.Try("RefreshMine", ns.H.RefreshMine) end
            end)
        end
        pcall(C_AuctionHouse.QueryOwnedAuctions, Sorts())
    end
end

function ns.CheckAuctions()
    if not (ns.AuctionOpen() and C_AuctionHouse and C_AuctionHouse.SendSearchQuery) then
        ns.Print("Open the auction house to check your auctions.")
        return false
    end
    results, queue, waitingFor = {}, {}, nil
    checkPending = true
    if C_AuctionHouse.QueryOwnedAuctions then pcall(C_AuctionHouse.QueryOwnedAuctions, Sorts()) end
    ns.ReadOwned()
    ns.QueueUnchecked()
    Pump()
    ns.RefreshMine()
    return true
end

-- Queues a look-up for each unsold item not yet checked or queued.
function ns.QueueUnchecked()
    local seen = {}
    for _, auction in ipairs(auctions) do
        if not auction.sold and not seen[auction.itemID] and results[auction.itemID] == nil
                and waitingFor ~= auction.itemID and not ns.Queued(auction.itemID) then
            seen[auction.itemID] = true
            queue[#queue + 1] = { itemID = auction.itemID, itemKey = auction.itemKey }
        end
    end
end

-- The game's answer to a look-up.
function ns.OnCompetition(itemID, itemKey)
    if not itemID or itemID ~= waitingFor then return end
    results[itemID] = { lowest = ns.ReadCompetition(itemID, itemKey) }
    waitingFor = nil
    Pump()
    ns.RefreshMine()
end

----------------------------------------------------------------------------
-- Cancelling
----------------------------------------------------------------------------

function ns.CancelCost(auction)
    if C_AuctionHouse and C_AuctionHouse.GetCancelCost and auction.auctionID then
        local ok, cost = pcall(C_AuctionHouse.GetCancelCost, auction.auctionID)
        if ok and tonumber(cost) then return cost end
    end
end

-- The first press asks (and says what the deposit costs), the second
-- cancels; called from the button's click.
function ns.PressCancel(auction)
    if armedID == auction.auctionID and armedAt and time() - armedAt <= ARM_TIME then
        armedID, armedAt = nil, nil
        local ok = pcall(C_AuctionHouse.CancelAuction, auction.auctionID)
        if ok then
            ns.Print(("Cancelled your %s; it comes back to you."):format(auction.name))
        else
            ns.Print("The game didn't cancel it; try its own Auctions tab.")
        end
        ns.RefreshMine()
        return ok
    end
    armedID, armedAt = auction.auctionID, time()
    ns.RefreshMine()
    local armed = armedAt
    if C_Timer and C_Timer.After then
        C_Timer.After(ARM_TIME + 0.1, function() if armedAt == armed then armedID, armedAt = nil, nil; ns.RefreshMine() end end)
    end
    return false
end

----------------------------------------------------------------------------
-- The panel
----------------------------------------------------------------------------

local function Button(...)
    return ns.Button(...)
end

function ns.RefreshMine()
    if ns.H and ns.H.RefreshMine then ns.Try("HouseMine", ns.H.RefreshMine) end
    if not (panel and panel:IsShown()) then return end
    offset = math.max(0, math.min(offset, #auctions - ROWS))
    local undercut, checking, unchecked = 0, 0, 0
    for _, auction in ipairs(auctions) do
        local state = ns.AuctionState(auction)
        if state == "undercut" then undercut = undercut + 1
        elseif state == "checking" then checking = checking + 1
        elseif state == "unknown" then unchecked = unchecked + 1 end
    end
    for i = 1, ROWS do
        local row, auction = rows[i], auctions[i + offset]
        row.auction = auction
        if auction then
            local state, by = ns.AuctionState(auction)
            row.name:SetText(auction.quantity > 1 and ("%s x%d"):format(auction.name, auction.quantity) or auction.name)
            row.price:SetText(auction.price and ns.MoneyText(auction.price) or "")
            local text = ({ sold = "|cff50d050sold|r", checking = "|cff808080checking...|r", lowest = "|cff50d050lowest|r",
                alone = "|cff50d050only one up|r", unknown = "|cff808080not checked|r" })[state]
            if state == "undercut" then text = "|cffff5050under by " .. ns.MoneyText(by) .. "|r" end
            local result = results[auction.itemID]
            if result and result.failed then text = "|cff808080no answer|r" end
            row.state:SetText(text or "")
            local armed = armedID == auction.auctionID
            if armed then
                local cost = ns.CancelCost(auction)
                row.cancel.label:SetText(cost and cost > 0 and ("Sure? Costs " .. ns.MoneyText(cost)) or "Press again")
                row.cancel:SetWidth(120)
            else
                row.cancel.label:SetText("Cancel")
                row.cancel:SetWidth(50)
            end
            row.cancel:SetShown(not auction.sold)
            row:Show()
        else
            row:Hide()
        end
    end
    if #auctions == 0 then
        status:SetText("You have nothing up for auction. (Press Check after opening the game's Auctions tab if this seems wrong.)")
    elseif checking > 0 then
        status:SetText(("Checking: %d to go."):format(checking))
    else
        local text = undercut > 0 and ("|cffff5050%d undercut.|r Cancel and post again to be lowest."):format(undercut)
            or (unchecked == 0 and "None of your auctions is undercut." or "")
        if unchecked > 0 then
            text = text .. (text ~= "" and " " or "") .. ("|cffaaaaaa%d not checked yet: press Check.|r"):format(unchecked)
        end
        status:SetText(text)
    end
end

local function CreatePanel()
    local height = ns.DOCK_HEIGHT
    panel = CreateFrame("Frame", "AuctionMateMine", UIParent)
    panel:SetSize(WIDTH, height)
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:Hide()
    panel.header = ns.StyleWindow(panel, function() ns.CloseAuctionWindow() end, ns.SaveDock)
    ns.AddTabs(panel.header, "mine")
    panel:SetScript("OnMouseWheel", function(_, delta) offset = math.max(0, offset - delta); ns.RefreshMine() end)
    tinsert(UISpecialFrames, "AuctionMateMine")

    checkButton = Button(panel, "Check", 60, function() ns.CheckAuctions() end)
    checkButton:SetPoint("BOTTOMRIGHT", -10, 8)

    -- Column headings, lined up with the rows' right-hand columns.
    local head = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    head:SetPoint("TOPLEFT", 12, -42)
    head:SetText("Item")
    local headPrice = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    headPrice:SetPoint("TOPRIGHT", -160, -42)
    headPrice:SetText("Yours each")
    local headState = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    headState:SetPoint("TOPRIGHT", -66, -42)
    headState:SetText("Lowest")

    rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(WIDTH - 20, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 10, -62 - (i - 1) * ROW_HEIGHT)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 2, 0)
        row.name:SetPoint("RIGHT", -210, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.price = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.price:SetPoint("RIGHT", -150, 0)
        row.state = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.state:SetPoint("RIGHT", -56, 0)
        row.cancel = Button(row, "Cancel", 50, function()
            if row.auction then ns.PressCancel(row.auction) end
        end)
        row.cancel:SetPoint("RIGHT", 0, 0)
        rows[i] = row
    end
    status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("BOTTOMLEFT", 10, 8)
    status:SetWidth(WIDTH - 90)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)

    panel:SetScript("OnShow", function(self)
        ns.PlaceDocked(self)
        if C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions and ns.AuctionOpen() then
            pcall(C_AuctionHouse.QueryOwnedAuctions, Sorts())
        end
        ns.ReadOwned()
        ns.RefreshMine()
    end)
    ns.Fit(panel, WIDTH, height)

    -- Keeps the look-ups going, and the cancel buttons honest.
    local elapsedTotal = 0
    panel:SetScript("OnUpdate", function(_, elapsed)
        elapsedTotal = elapsedTotal + elapsed
        if elapsedTotal < 0.5 then return end
        elapsedTotal = 0
        ns.Try("Pump", Pump)
    end)
end

function ns.MinePanel(create)
    if create and not panel then CreatePanel() end
    return panel
end

function ns.ShowMine(show)
    if show == nil then show = not (panel and panel:IsShown()) end
    if show then ns.ShowAuctionTab("mine") else ns.CloseAuctionWindow() end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "OWNED_AUCTIONS_UPDATED",
        "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_CANCELED", "ITEM_KEY_ITEM_INFO_RECEIVED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, arg)
    if event == "AUCTION_HOUSE_SHOW" then
        -- The docked window (Dock.lua) opens on the tab last used.
    elseif event == "AUCTION_HOUSE_CLOSED" then
        queue, waitingFor, checkPending = {}, nil, false
        ownedKnown = false
    elseif event == "OWNED_AUCTIONS_UPDATED" or event == "AUCTION_CANCELED" then
        if event == "OWNED_AUCTIONS_UPDATED" then ownedKnown = true end
        if (panel and panel:IsShown()) or (ns.H and ns.H.Current() == "mine") then
            ns.ReadOwned()
            if checkPending then ns.QueueUnchecked(); Pump() end
            ns.RefreshMine()
        end
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        if #queue > 0 then ns.Try("PumpChecks", Pump) end
        -- A name that wasn't there yet.
        local missing = false
        for _, auction in ipairs(auctions) do
            if auction.itemID == arg and auction.name == "Loading..." then missing = true end
        end
        if missing then
            ns.Try("ReadOwned", ns.ReadOwned)
            ns.Try("RefreshMine", ns.RefreshMine)
        end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        ns.Try("OnCompetition", ns.OnCompetition, arg)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if type(arg) == "table" then ns.Try("OnCompetition", ns.OnCompetition, arg.itemID, arg) end
    end
end)
