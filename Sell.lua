local addonName, ns = ...

-- The posting helper, on the game's own Sell tab. When you put an item in
-- the sell slot, the game looks up its current listings; once they arrive,
-- AuctionMate sets the price just under the lowest (never under your own
-- listing), once per item, so a price you type yourself is left alone. A
-- line above the Post button says what the lowest listing and the usual
-- price are, and warns when the price is far below the usual or below what
-- a vendor pays. It never posts anything itself.

local FAR_BELOW = 0.5       -- warn under half the usual price

local priced = {}           -- sell frame -> the item ID it last priced
local notes = {}            -- sell frame -> its line of text
local lowestSeen = {}       -- item ID -> { each, own } from the latest look-up

local function SellFrames()
    local house = AuctionHouseFrame
    if not house then return {} end
    local list = {}
    for _, key in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
        local frame = house[key]
        if frame and frame.IsShown and frame:IsShown() then list[#list + 1] = frame end
    end
    return list
end

-- The item ID in a sell frame's slot, or nil.
function ns.SellItemID(frame)
    if not (frame and frame.GetItem and C_Item and C_Item.GetItemID) then return nil end
    local ok, location = pcall(frame.GetItem, frame)
    if not ok or not location then return nil end
    local okID, itemID = pcall(C_Item.GetItemID, location)
    if okID and ns.Usable(itemID) and type(itemID) == "number" then return itemID end
end

local function PriceInput(frame)
    return frame.PriceInput or (frame.GetPriceInput and frame:GetPriceInput())
end

function ns.GetSellPrice(frame)
    local input = PriceInput(frame)
    if input and input.GetAmount then
        local ok, amount = pcall(input.GetAmount, input)
        if ok and type(amount) == "number" then return amount end
    end
end

-- Types the price into the game's price box, then lets the frame update
-- its total and deposit as it does when you type.
local function SetSellPrice(frame, copper)
    local input = PriceInput(frame)
    if not (input and input.SetAmount and pcall(input.SetAmount, input, copper)) then return false end
    for _, method in ipairs({ "UpdateTotalPrice", "UpdatePostState" }) do
        if frame[method] then pcall(frame[method], frame) end
    end
    return true
end

-- The lowest current listing of an item, from the game's look-up: copper
-- each and whether it's your own. Commodities (stackable goods) are listed
-- by unit price, other items by buyout.
function ns.ReadLowest(itemID, itemKey)
    local cheapest, own
    if C_AuctionHouse.GetNumCommoditySearchResults then
        local okCount, count = pcall(C_AuctionHouse.GetNumCommoditySearchResults, itemID)
        if okCount and type(count) == "number" then
            for i = 1, math.min(count, 50) do
                local ok, info = pcall(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, i)
                if ok and type(info) == "table" and type(info.unitPrice) == "number" and info.unitPrice > 0 then
                    if not cheapest or info.unitPrice < cheapest then cheapest, own = info.unitPrice, info.containsOwnerItem and true or false end
                end
            end
        end
    end
    if itemKey and C_AuctionHouse.GetNumItemSearchResults then
        local okCount, count = pcall(C_AuctionHouse.GetNumItemSearchResults, itemKey)
        if okCount and type(count) == "number" then
            for i = 1, math.min(count, 50) do
                local ok, info = pcall(C_AuctionHouse.GetItemSearchResultInfo, itemKey, i)
                local each = ok and type(info) == "table" and info.buyoutAmount
                if type(each) == "number" and each > 0 and (not cheapest or each < cheapest) then
                    cheapest, own = each, (info.containsOwnerItem or info.containsAccountItem) and true or false
                end
            end
        end
    end
    return cheapest, own
end

-- What the line above the Post button says for a price: text and colour
-- (r, g, b), or nil.
function ns.SellNote(itemID, price)
    local parts, r, g, b = {}, 0.8, 0.8, 0.8
    local seen = lowestSeen[itemID]
    if seen then
        parts[#parts + 1] = "Lowest listed: " .. ns.MoneyText(seen[1]) .. (seen[2] and " (yours)" or "")
    else
        parts[#parts + 1] = "None listed right now"
    end
    local usual, source, days = ns.UsualPrice(itemID)
    if usual then parts[#parts + 1] = ns.PriceWord(source, days) .. " " .. ns.MoneyText(usual) end
    local text = table.concat(parts, ", ") .. "."
    if ns.db.warn and type(price) == "number" and price > 0 then
        local vendor
        if C_Item and C_Item.GetItemInfo then
            local info = { pcall(C_Item.GetItemInfo, itemID) }
            vendor = info[1] and info[12]
        end
        if type(vendor) == "number" and vendor > 0 and price * 0.95 < vendor then
            text = text .. "\nA vendor pays more (" .. ns.MoneyText(vendor) .. " each) than this would after the auction house's cut."
            r, g, b = 1, 0.35, 0.35
        elseif usual and price < usual * FAR_BELOW then
            text = text .. ("\nThat's under half the usual price: check before posting.")
            r, g, b = 1, 0.35, 0.35
        end
    end
    return text, r, g, b
end

local function Note(frame)
    local label = notes[frame]
    if label then return label end
    label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    label:SetWidth(260)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(true)
    if frame.PostButton then
        label:SetPoint("BOTTOM", frame.PostButton, "TOP", 0, 6)
    else
        label:SetPoint("BOTTOM", frame, "BOTTOM", 0, 50)
    end
    notes[frame] = label
    return label
end

local function RefreshNote(frame)
    local itemID = ns.SellItemID(frame)
    local label = notes[frame]
    if not itemID or not ns.Active() then
        if label then label:Hide() end
        return
    end
    label = Note(frame)
    local text, r, g, b = ns.SellNote(itemID, ns.GetSellPrice(frame))
    label:SetText(text)
    label:SetTextColor(r, g, b)
    label:Show()
end

-- The game's look-up has answered: price the item, once per item placed.
function ns.OnSearchResults(itemID, itemKey)
    if not ns.Active() then return end
    for _, frame in ipairs(SellFrames()) do
        local slotID = ns.SellItemID(frame)
        if slotID and slotID == itemID then
            local lowest, own = ns.ReadLowest(itemID, itemKey)
            if lowest then
                lowestSeen[itemID] = { lowest, own }
                if not own then ns.NotePrice(itemID, lowest) end
            else
                lowestSeen[itemID] = nil
            end
            if priced[frame] ~= itemID then
                priced[frame] = itemID
                local price = lowest and ns.PostPrice(lowest, own)
                if price then
                    -- After the game's own default price, which it sets on the same answer.
                    C_Timer.After(0.1, function()
                        if ns.SellItemID(frame) == itemID then SetSellPrice(frame, price); RefreshNote(frame) end
                    end)
                end
            end
            RefreshNote(frame)
        end
    end
end

-- Every quarter second while a sell frame is shown: the note follows the
-- price you type, and a new item gets priced afresh.
local watcher = CreateFrame("Frame")
local elapsedTotal = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    elapsedTotal = elapsedTotal + elapsed
    if elapsedTotal < 0.25 then return end
    elapsedTotal = 0
    for frame in pairs(priced) do
        if not (frame:IsShown() and ns.SellItemID(frame)) then priced[frame] = nil end
    end
    for _, frame in ipairs(SellFrames()) do ns.Try("RefreshNote", RefreshNote, frame) end
end)
watcher:Hide()

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, arg)
    if event == "AUCTION_HOUSE_SHOW" then
        if ns.Active() then watcher:Show() end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        watcher:Hide()
        priced = {}
        lowestSeen = {}
        for _, label in pairs(notes) do label:Hide() end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        ns.Try("OnSearchResults", ns.OnSearchResults, arg)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if type(arg) == "table" and arg.itemID then ns.Try("OnSearchResults", ns.OnSearchResults, arg.itemID, arg) end
    end
end)

function ns.ForgetLowest() lowestSeen = {} end
