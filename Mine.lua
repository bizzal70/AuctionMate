local addonName, ns = ...

-- Your auctions, and which have been undercut. At the auction house the
-- "Your auctions" panel lists what you have up; Check looks up each item's
-- current listings, one search at a time (the game limits how fast
-- searches go), and marks each auction as still the lowest or undercut,
-- by how much. Cancel takes an auction down: press it twice, since the
-- deposit is lost. Cancelling happens in the click itself, as the game
-- only allows it from a real button press.

local WIDTH, ROW_HEIGHT, ROWS = 330, 20, 12
local WAIT = 4               -- seconds to wait for one look-up's answer
local ARM_TIME = 4

local panel, rows, status, checkButton
local offset = 0
local auctions = {}          -- { auctionID, itemID, itemKey, name, quantity, price (each), sold }
local results = {}           -- itemID -> { lowest = copper each not yours, or false when none }
local queue, waitingFor, waitingSince = {}, nil, nil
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
            if not name and C_Item and C_Item.GetItemNameByID then
                local okName, found = pcall(C_Item.GetItemNameByID, itemID)
                name = okName and found or nil
            end
            auctions[#auctions + 1] = {
                auctionID = info.auctionID, itemID = itemID, itemKey = info.itemKey,
                name = name or ("item " .. itemID), quantity = tonumber(info.quantity) or 1,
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
        if time() - waitingSince < WAIT then return end
        results[waitingFor] = results[waitingFor] or { failed = true, lowest = nil }
        waitingFor = nil
    end
    local api = C_AuctionHouse
    if #queue == 0 then return end
    if api.IsThrottledMessageSystemReady then
        local ok, ready = pcall(api.IsThrottledMessageSystemReady)
        if ok and ready == false then return end
    end
    local entry = table.remove(queue, 1)
    if pcall(api.SendSearchQuery, entry.itemKey, Sorts(), true) then
        waitingFor, waitingSince = entry.itemID, time()
    end
end

function ns.CheckAuctions()
    if not (ns.AuctionOpen() and C_AuctionHouse and C_AuctionHouse.SendSearchQuery) then
        ns.Print("Open the auction house to check your auctions.")
        return false
    end
    results, queue, waitingFor = {}, {}, nil
    if C_AuctionHouse.QueryOwnedAuctions then pcall(C_AuctionHouse.QueryOwnedAuctions, Sorts()) end
    ns.ReadOwned()
    local seen = {}
    for _, auction in ipairs(auctions) do
        if not auction.sold and not seen[auction.itemID] then
            seen[auction.itemID] = true
            queue[#queue + 1] = { itemID = auction.itemID, itemKey = auction.itemKey }
        end
    end
    Pump()
    ns.RefreshMine()
    return true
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

local function Fill(frame, r, g, b, a)
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
end

local function Button(parent, text, width, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, 20)
    Fill(button, 1, 1, 1, 0.08)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.12)
    button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.label:SetPoint("CENTER")
    button.label:SetText(text)
    button:SetScript("OnClick", function() onClick(button) end)
    return button
end

function ns.RefreshMine()
    if not (panel and panel:IsShown()) then return end
    offset = math.max(0, math.min(offset, #auctions - ROWS))
    local undercut, checking = 0, 0
    for _, auction in ipairs(auctions) do
        local state = ns.AuctionState(auction)
        if state == "undercut" then undercut = undercut + 1 elseif state == "checking" then checking = checking + 1 end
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
        status:SetText(undercut > 0 and ("|cffff5050%d undercut.|r Cancel and post again to be lowest."):format(undercut)
            or "None of your auctions is undercut.")
    end
end

local function CreatePanel()
    local height = 58 + ROWS * ROW_HEIGHT + 30
    panel = CreateFrame("Frame", "AuctionMateMine", UIParent)
    panel:SetSize(WIDTH, height)
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:Hide()
    Fill(panel, 0.05, 0.05, 0.06, 0.95)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint()
        if point then ns.db.minePoint = { point, relativePoint, x, y } end
    end)
    panel:SetScript("OnMouseWheel", function(_, delta) offset = math.max(0, offset - delta); ns.RefreshMine() end)
    tinsert(UISpecialFrames, "AuctionMateMine")

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("Your auctions")
    local close = Button(panel, "x", 20, function() ns.ShowMine(false) end)
    close:SetPoint("TOPRIGHT", -6, -6)
    checkButton = Button(panel, "Check", 60, function() ns.CheckAuctions() end)
    checkButton:SetPoint("TOPRIGHT", -32, -6)

    local head = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    head:SetPoint("TOPLEFT", 10, -32)
    head:SetText("Item                              Yours each      Lowest")

    rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Frame", nil, panel)
        row:SetSize(WIDTH - 20, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 10, -48 - (i - 1) * ROW_HEIGHT)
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
    status:SetWidth(WIDTH - 20)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)

    panel:SetScript("OnShow", function(self)
        self:ClearAllPoints()
        local saved, house = ns.db.minePoint, AuctionHouseFrame
        if type(saved) == "table" and saved[1] then
            self:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
        elseif house and house.IsShown and house:IsShown() then
            -- Under the game's window on its left, as the shopping lists sit on its right.
            self:SetPoint("TOPRIGHT", house, "TOPLEFT", -4, 0)
        else
            self:SetPoint("CENTER")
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
        pcall(Pump)
    end)
end

function ns.ShowMine(show)
    if not panel then CreatePanel() end
    if show == nil then show = not panel:IsShown() end
    if show then panel:Show() else panel:Hide() end
    ns.db.mineShown = show
end

function ns.MinePanel() return panel end

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "OWNED_AUCTIONS_UPDATED",
        "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_CANCELED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, arg)
    if event == "AUCTION_HOUSE_SHOW" then
        if ns.Active() and ns.db.mineShown ~= false then
            ns.ShowMine(true)
            -- Ask the game for your auctions; Check looks up the competition.
            if C_AuctionHouse and C_AuctionHouse.QueryOwnedAuctions then pcall(C_AuctionHouse.QueryOwnedAuctions, Sorts()) end
        end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if panel and panel:IsShown() then panel:Hide() end
        queue, waitingFor = {}, nil
    elseif event == "OWNED_AUCTIONS_UPDATED" or event == "AUCTION_CANCELED" then
        if panel and panel:IsShown() then ns.ReadOwned(); ns.RefreshMine() end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        pcall(ns.OnCompetition, arg)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if type(arg) == "table" then pcall(ns.OnCompetition, arg.itemID, arg) end
    end
end)
