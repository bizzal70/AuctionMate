local addonName, ns = ...

-- The posting helper, on the game's own Sell tab. When you put an item in
-- the sell slot, the game looks up its current listings; once they arrive,
-- AuctionMate suggests a price just under the lowest (never under your own
-- listing), under the Post button, with the lowest listing and the usual
-- price, and warns when the price you type is far below the usual or below
-- what a vendor pays. It never touches the game's price box or posts:
-- typing into the game's own sell window from an addon taints it, and the
-- game then blocks its own windows ("AuctionMate has been blocked from an
-- action only available to the Blizzard UI").

local FAR_BELOW = 0.5       -- warn under half the usual price

local notes = {}            -- sell frame -> { big, small } lines of text
local lowestSeen = {}       -- item ID, or its ending (ns.VersionKey) -> { each, own, others } from the latest look-up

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

-- And its link, for the ending.
local function SellLink(frame)
    if not (frame and frame.GetItem and C_Item and C_Item.GetItemLink) then return nil end
    local ok, location = pcall(frame.GetItem, frame)
    if not ok or not location then return nil end
    local okLink, link = pcall(C_Item.GetItemLink, location)
    return okLink and ns.Usable(link) and link or nil
end
local function Seen(itemID, link) return lowestSeen[ns.VersionKey(itemID, link) or itemID] end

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

-- The lowest current listing of an item, from the game's look-up: copper
-- each and whether it's your own. Commodities (stackable goods) are listed
-- by unit price, other items by buyout. With a link to gear with a random
-- ending, only that ending's listings; the third value is then the lowest
-- of the other endings.
function ns.ReadLowest(itemID, itemKey, link)
    local cheapest, own, others
    local version = ns.VersionKey(itemID, link)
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
                if version and type(each) == "number" and each > 0 and ns.VersionKey(itemID, info.itemLink) ~= version then
                    if not (info.containsOwnerItem or info.containsAccountItem) and (not others or each < others) then others = each end
                    each = nil
                end
                if type(each) == "number" and each > 0 and (not cheapest or each < cheapest) then
                    cheapest, own = each, (info.containsOwnerItem or info.containsAccountItem) and true or false
                end
            end
        end
    end
    return cheapest, own, others
end

-- The suggested price for an item from the latest look-up, or nil.
function ns.SuggestedPrice(itemID, link)
    local seen = Seen(itemID, link)
    return seen and seen[1] and ns.PostPrice(seen[1], seen[2]) or nil
end

-- The big line under the Post button: the price to type, or that you have.
-- Text and colour (r, g, b), or nil when there's nothing to go by.
function ns.SuggestLine(itemID, price, link)
    local suggested = ns.SuggestedPrice(itemID, link)
    if not suggested then return nil end
    if price == suggested then
        return "Priced at the suggestion: " .. ns.MoneyText(suggested), 0.35, 0.85, 0.35
    end
    local why = Seen(itemID, link)[2] and "the same as your own listing" or (ns.UndercutText() .. " listing")
    return "Price it at " .. ns.MoneyText(suggested) .. "\n|cffbbbbbb(" .. why .. ")|r", 1, 0.82, 0.2
end

-- What the smaller lines under it say for a price: text and colour
-- (r, g, b), or nil.
function ns.SellNote(itemID, price, link)
    local parts, r, g, b = {}, 0.8, 0.8, 0.8
    local seen = Seen(itemID, link)
    if seen and not seen[1] then
        parts[#parts + 1] = "None like this listed, other versions from " .. ns.MoneyText(seen[3])
    elseif seen then
        parts[#parts + 1] = "Lowest listed: " .. ns.MoneyText(seen[1]) .. (seen[2] and " (yours)" or "")
    else
        parts[#parts + 1] = "None listed right now"
    end
    local usual, source, days, seen = ns.UsualPrice(itemID, link)
    if usual then parts[#parts + 1] = ns.PriceWord(source, days, false, seen) .. " " .. ns.MoneyText(usual) end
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

-- Under the Post button, where Forever's sell window has room (above it
-- are the game's own Deposit and Total Price lines).
local function Note(frame)
    local note = notes[frame]
    if note then return note end
    note = {}
    for i, font in ipairs({ "GameFontNormalLarge", "GameFontHighlightSmall" }) do
        local label = frame:CreateFontString(nil, "OVERLAY", font)
        label:SetWidth(320)
        label:SetJustifyH("CENTER")
        label:SetWordWrap(true)
        note[i] = label
    end
    if frame.PostButton then
        note[1]:SetPoint("TOP", frame.PostButton, "BOTTOM", 0, -12)
    else
        note[1]:SetPoint("BOTTOM", frame, "BOTTOM", 0, 90)
    end
    note[2]:SetPoint("TOP", note[1], "BOTTOM", 0, -8)
    notes[frame] = note
    return note
end

local function HideNote(note)
    if note then note[1]:Hide(); note[2]:Hide() end
end

local function RefreshNote(frame)
    local itemID = ns.SellItemID(frame)
    if not itemID or not ns.Active() then HideNote(notes[frame]); return end
    local note = Note(frame)
    local price, link = ns.GetSellPrice(frame), SellLink(frame)
    local big, r, g, b = ns.SuggestLine(itemID, price, link)
    note[1]:SetText(big or " ")
    if big then note[1]:SetTextColor(r, g, b) end
    note[1]:Show()
    local text, r2, g2, b2 = ns.SellNote(itemID, price, link)
    note[2]:SetText(text)
    note[2]:SetTextColor(r2, g2, b2)
    note[2]:Show()
end

-- The game's look-up has answered: what to suggest for the item.
function ns.OnSearchResults(itemID, itemKey)
    if not ns.Active() then return end
    for _, frame in ipairs(SellFrames()) do
        local slotID = ns.SellItemID(frame)
        if slotID and slotID == itemID then
            local link = SellLink(frame)
            local lowest, own, others = ns.ReadLowest(itemID, itemKey, link)
            local key = ns.VersionKey(itemID, link) or itemID
            if lowest or others then
                lowestSeen[key] = { lowest, own, others }
                if lowest and not own then ns.NotePrice(key, lowest) end
            else
                lowestSeen[key] = nil
            end
            RefreshNote(frame)
        end
    end
end

-- Every quarter second while a sell frame is shown: the note follows the
-- price you type.
local watcher = CreateFrame("Frame")
local elapsedTotal = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    elapsedTotal = elapsedTotal + elapsed
    if elapsedTotal < 0.25 then return end
    elapsedTotal = 0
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
        lowestSeen = {}
        for _, note in pairs(notes) do HideNote(note) end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        ns.Try("OnSearchResults", ns.OnSearchResults, arg)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if type(arg) == "table" and arg.itemID then ns.Try("OnSearchResults", ns.OnSearchResults, arg.itemID, arg) end
    end
end)

function ns.ForgetLowest() lowestSeen = {} end
