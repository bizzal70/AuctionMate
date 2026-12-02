local _, ns = ...

-- The Buy tab: kinds of thing on the left, a search box, the results, and
-- one item's listings with what to buy. Stackable goods go the game's way:
-- Buy asks for a price (the game holds it a few seconds), Confirm pays it.
-- Other items: choose a listing, then press Buy twice.

local H = ns.H
local Call = H.Call
local view = {}
H.AddView("buy", nil)

local searchBox, sortButton, backButton, kinds, results, listings, buyPanel
local title, usualText, itemIcon
local amountBox, amountLabel, totalText, buyButton, bidButton, noteText
local minus10, minus1, plus1, plus10

local open = {}              -- category -> opened out
local chosenKind             -- the category in force, or nil for everything
local sortBy = "price"       -- price, name or have
local browsing = false       -- waiting for a search's answer
local lastSearch = ""
local item                   -- { itemKey, itemID, name, commodity }, while one is open
local listed = {}            -- its listings
local picked                 -- the chosen listing (not stackable goods)
local quantity = 1
local quote                  -- { state = "asking"/"ready"/"paying", total, at }

local SORTS = { "price", "name", "have" }
local SORT_LABEL = { price = "Cheapest first", name = "By name", have = "Most first" }

----------------------------------------------------------------------------
-- Searching
----------------------------------------------------------------------------

local function Sorts()
    local order = Enum and Enum.AuctionHouseSortOrder or {}
    local first = sortBy == "name" and (order.Name or 1) or (order.Price or 0)
    local second = sortBy == "name" and (order.Price or 0) or (order.Name or 1)
    return { { sortOrder = first, reverseSort = false }, { sortOrder = second, reverseSort = false } }
end

local function ItemSorts()
    local order = Enum and Enum.AuctionHouseSortOrder or {}
    return { { sortOrder = order.Buyout or 4, reverseSort = false }, { sortOrder = order.Bid or 3, reverseSort = false } }
end
H.ItemSorts = ItemSorts

-- Starts a search: words (may be empty) within the chosen kind.
function H.Search(words)
    if not ns.AuctionOpen() then return false end
    words = (words or ""):match("^%s*(.-)%s*$")
    local filters = {}
    for _, filter in ipairs(chosenKind and chosenKind.filters or {}) do
        filters[#filters + 1] = { classID = filter.classID, subClassID = filter.subClassID, inventoryType = filter.inventoryType }
    end
    lastSearch = words
    H.CloseItem(true)
    browsing = true
    results:SetItems({}, "Searching...")
    local ok = pcall(C_AuctionHouse.SendBrowseQuery, {
        searchString = words, sorts = Sorts(), filters = {}, itemClassFilters = filters,
    })
    if not ok then
        browsing = false
        results:SetItems({}, "The auction house didn't take that search. Try again in a moment.")
    end
    return ok
end

-- From a shopping list: search for a name on this tab.
function H.SearchFor(name, itemID)
    chosenKind = nil
    H.ShowTab("buy")
    searchBox:SetText(name or "")
    H.RefreshKinds()
    return H.Search(name)
end

local function ReadResults()
    local list = {}
    for _, result in ipairs(Call(C_AuctionHouse.GetBrowseResults) or {}) do
        local key = result.itemKey
        if type(key) == "table" and ns.Usable(key.itemID) then
            local info = H.KeyInfo(key)
            list[#list + 1] = {
                itemKey = key, itemID = key.itemID, price = tonumber(result.minPrice) or 0,
                have = tonumber(result.totalQuantity) or 0, mine = result.containsOwnerItem,
                name = info and info.itemName or (C_Item and Call(C_Item.GetItemNameByID, key.itemID)) or "...",
                quality = info and info.quality, icon = info and info.iconFileID,
                commodity = info and info.isCommodity,
            }
        end
    end
    if sortBy == "have" then table.sort(list, function(a, b) return a.have > b.have end) end
    return list
end

local function FullResults()
    return Call(C_AuctionHouse.HasFullBrowseResults) ~= false
end

function H.ShowResults(keep)
    if not results then return end
    local list = ReadResults()
    local message
    if #list == 0 then
        if browsing then message = "Searching..."
        elseif lastSearch ~= "" then message = ("Nothing called \"%s\" is up for sale."):format(lastSearch)
        else message = "Type a name and press Search, or choose a kind of thing on the left." end
    end
    results:SetItems(list, message, keep)
    if H.Current() == "buy" and not item then
        if #list > 0 then H.Say(("%d%s kinds of thing found."):format(#list, FullResults() and "" or "+")) end
        H.PadRefresh(not keep and results.rows[1] and results.rows[1]:IsShown() and results.rows[1] or nil)
    end
end

----------------------------------------------------------------------------
-- Kinds of thing
----------------------------------------------------------------------------

function H.RefreshKinds()
    if not kinds then return end
    local list = { { label = "Everything", depth = 0 } }
    local function Add(category, depth)
        if type(category) ~= "table" or type(category.name) ~= "string" then return end
        local token = category.HasFlag and Call(category.HasFlag, category, "WOW_TOKEN_FLAG")
        if token then return end
        local subs = type(category.subCategories) == "table" and #category.subCategories > 0
        list[#list + 1] = { label = category.name, depth = depth, category = category, subs = subs }
        if subs and open[category] then
            for _, sub in ipairs(category.subCategories) do Add(sub, depth + 1) end
        end
    end
    if type(AuctionCategories) == "table" then
        for _, category in ipairs(AuctionCategories) do Add(category, 0) end
    end
    kinds:SetItems(list, nil, true)
end

local function PressKind(entry)
    local category = entry.category
    if category and entry.subs then
        -- Press the open, chosen one again to fold it up.
        open[category] = not (open[category] and chosenKind == category) or nil
    end
    chosenKind = category
    H.RefreshKinds()
    H.Search(searchBox:GetText())
end

----------------------------------------------------------------------------
-- One item
----------------------------------------------------------------------------

local function CancelQuote()
    if quote then
        quote = nil
        pcall(C_AuctionHouse.CancelCommoditiesPurchase)
    end
end

local function QueryItem()
    if not item then return end
    pcall(C_AuctionHouse.SendSearchQuery, item.itemKey, item.commodity and {} or ItemSorts(), false)
end

function H.OpenItem(entry)
    CancelQuote()
    item = { itemKey = entry.itemKey, itemID = entry.itemID, name = entry.name, commodity = entry.commodity,
        quality = entry.quality, icon = entry.icon, waiting = true }
    listed, picked, quantity = {}, nil, 1
    amountBox:SetText("1")
    QueryItem()
    H.RefreshItem()
    H.PadRefresh(backButton)
end

function H.CloseItem(quiet)
    CancelQuote()
    H.Disarm()
    item = nil
    if not buyPanel then return end
    H.RefreshItem()
    if not quiet then H.ShowResults(true) end
end

local function ReadListings()
    listed = {}
    if not item then return end
    if item.commodity then
        local count = tonumber(Call(C_AuctionHouse.GetNumCommoditySearchResults, item.itemID)) or 0
        for i = 1, math.min(count, 100) do
            local info = Call(C_AuctionHouse.GetCommoditySearchResultInfo, item.itemID, i)
            if type(info) == "table" and tonumber(info.unitPrice) then
                local mine = tonumber(info.numOwnerItems) or (info.containsOwnerItem and info.quantity) or 0
                listed[#listed + 1] = { price = info.unitPrice, quantity = tonumber(info.quantity) or 1, mine = mine,
                    sellers = tonumber(info.totalNumberOfOwners) or 1,
                    seller = type(info.owners) == "table" and info.owners[1] or nil }
            end
        end
    else
        local count = tonumber(Call(C_AuctionHouse.GetNumItemSearchResults, item.itemKey)) or 0
        for i = 1, math.min(count, 100) do
            local info = Call(C_AuctionHouse.GetItemSearchResultInfo, item.itemKey, i)
            if type(info) == "table" then
                listed[#listed + 1] = { price = tonumber(info.buyoutAmount), bid = tonumber(info.minBid), auctionID = info.auctionID,
                    quantity = tonumber(info.quantity) or 1, link = info.itemLink, left = info.timeLeft,
                    mine = (info.containsOwnerItem or info.containsAccountItem) and 1 or 0,
                    seller = type(info.owners) == "table" and info.owners[1] or nil, bidder = info.bidder }
            end
        end
    end
end

-- What `wanted` of a stackable good costs from the cheapest up (yours left
-- out), and how many there are to have.
function ns.CostOf(list, wanted)
    local total, got = 0, 0
    for _, entry in ipairs(list) do
        local free = math.max(0, entry.quantity - (entry.mine or 0))
        local take = math.min(free, wanted - got)
        total, got = total + take * entry.price, got + take
        if got >= wanted then break end
    end
    return total, got
end

local function Available()
    local count = 0
    for _, entry in ipairs(listed) do count = count + math.max(0, entry.quantity - (entry.mine or 0)) end
    return count
end

local function SetQuantity(value)
    local most = Available()
    value = math.max(1, math.floor(tonumber(value) or 1))
    if most > 0 then value = math.min(value, most) end
    if value ~= quantity then CancelQuote() end
    quantity = value
    if amountBox:GetText() ~= tostring(value) then amountBox:SetText(tostring(value)) end
    H.RefreshBuy()
end

-- "12% under usual", and its colour.
function ns.AgainstUsual(itemID, price)
    local usual = ns.UsualPrice(itemID)
    if not (usual and usual > 0 and price and price > 0) then return nil end
    local percent = math.floor((price / usual - 1) * 100 + 0.5)
    if percent == 0 then return "usual", 0.8, 0.8, 0.8 end
    if percent < 0 then return ("%d%% under"):format(-percent), 0.35, 0.9, 0.35 end
    if percent > 999 then return "way over", 1, 0.45, 0.4 end
    return ("%d%% over"):format(percent), percent > 25 and 1 or 0.9, percent > 25 and 0.45 or 0.75, percent > 25 and 0.4 or 0.4
end

function H.RefreshBuy()
    if not item then return end
    local money = tonumber(GetMoney and Call(GetMoney)) or 0
    for _, part in ipairs({ amountBox, amountLabel, minus10, minus1, plus1, plus10 }) do part:SetShown(item.commodity and true or false) end
    bidButton:Hide()
    noteText:SetText("")
    if item.waiting then
        totalText:SetText("Looking it up...")
        buyButton:SetLabel("Buy")
        buyButton:Allow(false)
        return
    end
    if #listed == 0 then
        totalText:SetText("None for sale right now.")
        buyButton:SetLabel("Buy")
        buyButton:Allow(false)
        return
    end
    if item.commodity then
        local total, got = ns.CostOf(listed, quantity)
        if quote and quote.total then total = quote.total end
        totalText:SetText(got == 0 and "Only your own are for sale." or ("%d for %s"):format(quantity, ns.MoneyText(total)))
        noteText:SetText(got > 0 and ("%s each on average"):format(ns.MoneyText(total / math.max(1, quantity))) or "")
        if quote and quote.state == "asking" then
            buyButton:SetLabel("Asking...")
            buyButton:Allow(false)
        elseif quote and quote.state == "paying" then
            buyButton:SetLabel("Buying...")
            buyButton:Allow(false)
        elseif quote and quote.state == "ready" then
            buyButton:SetLabel("Confirm: pay " .. ns.MoneyText(quote.total))
            buyButton:Allow(quote.total <= money)
        else
            buyButton:SetLabel("Buy")
            buyButton:Allow(got >= quantity and got > 0 and total <= money)
            if total > money then noteText:SetText("|cffff6060You don't have that much money.|r") end
        end
        return
    end
    if not picked then
        totalText:SetText("Choose one from the list.")
        buyButton:SetLabel("Buy")
        buyButton:Allow(false)
        return
    end
    local lines = {}
    if picked.price then lines[#lines + 1] = "Buy it for " .. ns.MoneyText(picked.price) end
    if picked.bid then lines[#lines + 1] = (picked.price and "or bid " or "Bid ") .. ns.MoneyText(picked.bid) end
    totalText:SetText(table.concat(lines, "\n"))
    if picked.mine > 0 then
        buyButton:SetLabel("Yours")
        buyButton:Allow(false)
        return
    end
    if H.Armed(buyButton, picked.auctionID) then
        buyButton:SetLabel("Sure? Pay " .. ns.MoneyText(picked.price))
    else
        buyButton:SetLabel("Buy")
    end
    buyButton:Allow(picked.price and picked.price <= money)
    if picked.price and picked.price > money then noteText:SetText("|cffff6060You don't have that much money.|r") end
    if picked.bid then
        bidButton:Show()
        bidButton:SetLabel(H.Armed(bidButton, picked.auctionID) and "Sure? Bid it" or "Bid")
        bidButton:Allow(picked.bid <= money)
    end
end

function H.RefreshItem()
    if not buyPanel then return end
    local on = item ~= nil
    for _, part in ipairs({ kinds.frame, results.frame, searchBox, view.search, sortButton }) do part:SetShown(not on) end
    for _, part in ipairs({ backButton, title, usualText, itemIcon, listings.frame, buyPanel, view.again }) do part:SetShown(on) end
    if not on then return end
    title:SetText(item.name or "")
    title:SetTextColor(H.QualityColor(item.quality))
    itemIcon:SetTexture(item.icon)
    local usual, source, days = ns.UsualPrice(item.itemID)
    usualText:SetText(usual and (ns.PriceWord(source, days, true) .. ": " .. ns.MoneyText(usual) .. " each") or "No usual price known yet")
    listings:SetItems(listed, item.waiting and "Looking it up..." or "None for sale right now.", true)
    H.RefreshBuy()
end

local function PressBuy()
    if not item then return end
    if item.commodity then
        if quote and quote.state == "ready" then
            quote.state, quote.at = "paying", GetTime()
            local ok = pcall(C_AuctionHouse.ConfirmCommoditiesPurchase, item.itemID, quantity)
            if not ok then CancelQuote(); H.Say("The game didn't take that. Nothing was bought.", true) end
        elseif not quote then
            quote = { state = "asking", at = GetTime() }
            local ok = pcall(C_AuctionHouse.StartCommoditiesPurchase, item.itemID, quantity)
            if not ok then quote = nil; H.Say("The game didn't take that. Nothing was bought.", true) end
        end
        H.RefreshBuy()
        return
    end
    if not (picked and picked.price) then return end
    if H.Arm(buyButton, picked.auctionID, "Sure? Pay " .. ns.MoneyText(picked.price), H.RefreshBuy) then
        if pcall(C_AuctionHouse.PlaceBid, picked.auctionID, picked.price) then
            H.Say("Buying " .. item.name .. "...")
        else
            H.Say("The game didn't take that. Nothing was bought.", true)
        end
        H.RefreshBuy()
    end
end

local function PressBid()
    if not (item and picked and picked.bid) then return end
    if H.Arm(bidButton, picked.auctionID, "Sure? Bid it", H.RefreshBuy) then
        if pcall(C_AuctionHouse.PlaceBid, picked.auctionID, picked.bid) then
            H.Say(("Bid %s on %s."):format(ns.MoneyText(picked.bid), item.name))
        end
        H.RefreshBuy()
    end
end

----------------------------------------------------------------------------
-- Building it
----------------------------------------------------------------------------

local LEFT_BAND = { [0] = "under 30 min", "30 min to 2 h", "2 to 12 h", "over 12 h" }

function view.build(_, parent)
    searchBox = H.Box(parent, 300)
    searchBox:SetPoint("TOPLEFT", 200, 0)
    ns.Hint(searchBox, "Item name, or part of one")
    searchBox.hint:SetPoint("LEFT", 8, 0)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus(); H.Search(self:GetText()) end)
    view.search = H.Button(parent, "Search", 90, function() searchBox:ClearFocus(); H.Search(searchBox:GetText()) end, "go")
    view.search:SetPoint("LEFT", searchBox, "RIGHT", 6, 0)
    sortButton = H.Button(parent, SORT_LABEL[sortBy], 130, function()
        for i, key in ipairs(SORTS) do if key == sortBy then sortBy = SORTS[i % #SORTS + 1] break end end
        sortButton:SetLabel(SORT_LABEL[sortBy])
        if sortBy == "have" then H.ShowResults() else H.Search(lastSearch) end
    end)
    sortButton:SetPoint("LEFT", view.search, "RIGHT", 6, 0)

    kinds = H.List(parent, {
        columns = {}, noHead = true,
        fill = function(row, entry)
            row.name:SetText(("   "):rep(entry.depth) .. (entry.subs and (open[entry.category] and "- " or "+ ") or "") .. entry.label)
            local on = entry.category == chosenKind
            row.name:SetTextColor(on and 1 or 0.85, on and 0.9 or 0.85, on and 0.6 or 0.85)
        end,
        chosen = function(entry) return entry.category == chosenKind end,
        click = PressKind,
    })
    kinds.frame:SetPoint("TOPLEFT", 0, 0)
    kinds.frame:SetPoint("BOTTOMLEFT", 0, 0)
    kinds.frame:SetWidth(192)

    results = H.List(parent, {
        icon = true, nameTitle = "Item",
        columns = {
            { key = "have", title = "For sale", width = 70 },
            { key = "price", title = "From, each", width = 150 },
            { key = "against", title = "Against usual", width = 110 },
        },
        fill = function(row, entry)
            row.icon:SetTexture(entry.icon)
            row.name:SetText(entry.name)
            row.name:SetTextColor(H.QualityColor(entry.quality))
            row.have:SetText(entry.have > 0 and tostring(entry.have) or "")
            row.price:SetText(entry.price > 0 and ns.MoneyText(entry.price) or "bids only")
            local text, r, g, b = ns.AgainstUsual(entry.itemID, entry.price)
            row.against:SetText(text or "")
            if text then row.against:SetTextColor(r, g, b) end
        end,
        click = function(entry) H.OpenItem(entry) end,
        tip = function(entry, row)
            H.Tip(row, function(tip)
                local key = entry.itemKey
                if tip.SetItemKey then tip:SetItemKey(key.itemID, key.itemLevel or 0, key.itemSuffix or 0) else tip:SetItemByID(key.itemID) end
            end)
        end,
    })
    results.frame:SetPoint("BOTTOMRIGHT", 0, 0)

    backButton = H.Button(parent, "< Back", 80, function() H.CloseItem() end)
    backButton:SetPoint("TOPLEFT", 0, 0)
    itemIcon = parent:CreateTexture(nil, "ARTWORK")
    itemIcon:SetPoint("LEFT", backButton, "RIGHT", 12, 0)
    title = H.Text(parent, "GameFontNormalLarge")
    title:SetPoint("LEFT", itemIcon, "RIGHT", 8, 0)
    title:SetWordWrap(false)
    usualText = H.Text(parent, "GameFontHighlight", "RIGHT")
    usualText:SetPoint("TOPRIGHT", 0, -6)
    title:SetPoint("RIGHT", usualText, "LEFT", -12, 0)

    listings = H.List(parent, {
        nameTitle = "Price each",
        columns = {
            { key = "count", title = "How many", width = 70 },
            { key = "against", title = "Against usual", width = 100 },
            { key = "who", title = "Seller", width = 150, justify = "RIGHT" },
        },
        fill = function(row, entry)
            row.name:SetText(entry.price and ns.MoneyText(entry.price) or ("bid " .. ns.MoneyText(entry.bid or 0)))
            row.count:SetText(tostring(entry.quantity))
            local text, r, g, b = ns.AgainstUsual(item and item.itemID, entry.price)
            row.against:SetText(text or "")
            if text then row.against:SetTextColor(r, g, b) end
            local who = entry.seller or ""
            if entry.sellers and entry.sellers > 1 then who = entry.sellers .. " sellers" end
            if entry.left and LEFT_BAND[entry.left] then who = LEFT_BAND[entry.left] end
            if entry.mine > 0 then who = "|cff66ccffyours|r" end
            row.who:SetText(who)
        end,
        chosen = function(entry) return entry == picked end,
        click = function(entry)
            if item.commodity then
                -- Everything up to and including this price.
                local count = 0
                for _, other in ipairs(listed) do
                    if other.price <= entry.price then count = count + math.max(0, other.quantity - other.mine) end
                end
                SetQuantity(count)
            else
                picked = entry
                H.Disarm()
                listings:Refresh()
                H.RefreshBuy()
            end
        end,
        tip = function(entry, row)
            H.Tip(row, function(tip)
                if entry.link then tip:SetHyperlink(entry.link) else tip:SetItemByID(item.itemID) end
                if item.commodity then tip:AddLine("Press to want everything up to this price.", 0.4, 0.9, 0.4, true) end
            end)
        end,
    })
    listings.frame:SetPoint("BOTTOMLEFT", 0, 0)

    buyPanel = H.Panel(parent)
    buyPanel:SetPoint("BOTTOMRIGHT", 0, 0)
    buyPanel:SetWidth(300)
    amountLabel = H.Text(buyPanel, "GameFontHighlight", "CENTER")
    amountLabel:SetPoint("TOPLEFT", 12, -12)
    amountLabel:SetText("How many")
    amountBox = H.Box(buyPanel, 70, true, 5)
    amountBox:SetJustifyH("CENTER")
    amountBox:SetScript("OnTextChanged", function(self, byHand) if byHand then
        local value = tonumber(self:GetText())
        if value and value ~= quantity then SetQuantity(value) end
    end end)
    local function Step(text, by)
        return H.Button(buyPanel, text, 44, function() SetQuantity((quantity == 1 and by == 10) and 10 or quantity + by) end)
    end
    minus10, minus1, plus1, plus10 = Step("-10", -10), Step("-1", -1), Step("+1", 1), Step("+10", 10)
    totalText = H.Text(buyPanel, "GameFontNormalLarge", "CENTER")
    noteText = H.Text(buyPanel, "GameFontHighlight", "CENTER")
    buyButton = H.Button(buyPanel, "Buy", 270, PressBuy, "go")
    buyButton.tall, buyButton.fixed = true, true
    bidButton = H.Button(buyPanel, "Bid", 130, PressBid)
    view.again = H.Button(buyPanel, "Look again", 130, function()
        if item then item.waiting = true; CancelQuote(); QueryItem(); H.RefreshItem() end
    end)

    H.OnLayout(function(M)
        local top = -(M.button + 8)
        results.frame:SetPoint("TOPLEFT", 200, top)
        itemIcon:SetSize(M.button, M.button)
        listings.frame:SetPoint("TOPLEFT", 0, top)
        listings.frame:SetPoint("TOPRIGHT", -310, top)
        buyPanel:SetPoint("TOPRIGHT", 0, top)
        local y = -34
        minus10:SetPoint("TOPLEFT", buyPanel, "TOPLEFT", 12, y)
        minus1:SetPoint("LEFT", minus10, "RIGHT", 4, 0)
        amountBox:SetPoint("LEFT", minus1, "RIGHT", 4, 0)
        plus1:SetPoint("LEFT", amountBox, "RIGHT", 4, 0)
        plus10:SetPoint("LEFT", plus1, "RIGHT", 4, 0)
        y = y - M.button - 20
        totalText:SetPoint("TOPLEFT", buyPanel, "TOPLEFT", 10, y)
        totalText:SetPoint("TOPRIGHT", buyPanel, "TOPRIGHT", -10, y)
        y = y - 44
        noteText:SetPoint("TOPLEFT", buyPanel, "TOPLEFT", 10, y)
        noteText:SetPoint("TOPRIGHT", buyPanel, "TOPRIGHT", -10, y)
        y = y - 28
        buyButton:SetPoint("TOP", buyPanel, "TOP", 0, y)
        y = y - M.button - 20
        bidButton:SetPoint("TOP", buyPanel, "TOP", 0, y)
        view.again:SetPoint("BOTTOM", buyPanel, "BOTTOM", 0, 12)
    end)
    H.RefreshKinds()
    H.ShowResults()
    H.RefreshItem()
end

function view.show()
    H.RefreshKinds()
    if item then item.waiting = true; QueryItem(); H.RefreshItem() else H.ShowResults(true) end
end
function view.leave() CancelQuote(); H.RefreshBuy() end
function view.back()
    if item then H.CloseItem(); return true end
end
function view.hide() CancelQuote(); item = nil end
function view.target() return item and backButton or (kinds and kinds.rows[1]) end
function view.tick()
    -- The game holds a price only so long.
    if quote and quote.state == "ready" and C_AuctionHouse.GetQuoteDurationRemaining then
        local left = Call(C_AuctionHouse.GetQuoteDurationRemaining)
        if left == 0 then CancelQuote(); H.Say("That price ran out. Press Buy for a fresh one.", true); H.RefreshBuy() end
    elseif quote and quote.state ~= "ready" and GetTime() - quote.at > 8 then
        local paying = quote.state == "paying"
        CancelQuote()
        H.Say(paying and "The auction house didn't answer. Check your mail before buying again." or "The auction house didn't answer. Press Buy again.", true)
        H.RefreshBuy()
    end
end
do
    local entry = H.View("buy")
    for key, value in pairs(view) do entry[key] = value end
end

-- Where the search box is the one with the cursor, a shift-clicked link
-- goes in as its name.
local function InsertLink(link)
    if searchBox and searchBox.HasFocus and searchBox:HasFocus() and type(link) == "string" then
        local _, name = ns.ParseItem(link)
        if name then searchBox:SetText(name) end
    end
end
if hooksecurefunc then
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
    if type(ChatFrameUtil) == "table" and ChatFrameUtil.InsertLink then pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", InsertLink) end
end

local infoPending = false
local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE",
        "ITEM_KEY_ITEM_INFO_RECEIVED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "COMMODITY_PRICE_UPDATED",
        "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
        "PLAYER_MONEY" }) do
    pcall(events.RegisterEvent, events, event)
end
local function Requested(itemID) return H.Current() == "buy" and item and item.itemID == itemID end
events:SetScript("OnEvent", function(_, event, arg, arg2)
    if not (ns.db and results and H.Frame() and H.Frame():IsShown()) then return end
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        browsing = false
        ns.Try("ShowResults", H.ShowResults, event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED")
        -- A few more pages, so the list isn't cut short.
        if not FullResults() and #results.items < 500 then pcall(C_AuctionHouse.RequestMoreBrowseResults) end
    elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        browsing = false
        results:SetItems({}, "The auction house couldn't search just now. Try again in a moment.")
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        if not infoPending and not item and C_Timer and C_Timer.After then
            infoPending = true
            C_Timer.After(0.3, function() infoPending = false; if not item then ns.Try("ShowResults", H.ShowResults, true) end end)
        end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        if Requested(arg) then
            item.commodity, item.waiting = true, false
            ReadListings()
            local each = listed[1]
            if each and each.mine == 0 then ns.NotePrice(item.itemID, each.price) end
            H.RefreshItem()
            H.PadRefresh(buyButton)
        end
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if type(arg) == "table" and Requested(arg.itemID) then
            item.commodity, item.waiting = false, false
            local before = picked and picked.auctionID
            ReadListings()
            picked = nil
            for _, entry in ipairs(listed) do if before and entry.auctionID == before then picked = entry end end
            H.RefreshItem()
            H.PadRefresh(listings.rows[1])
        end
    elseif event == "COMMODITY_PRICE_UPDATED" then
        if quote and quote.state == "asking" and item then
            local expected = ns.CostOf(listed, quantity)
            quote.state, quote.total = "ready", tonumber(arg2) or expected
            if expected > 0 and quote.total > expected * 1.05 then
                H.Say("The price went up while you were looking: check it before confirming.", true)
            else
                H.Say("Press Confirm to pay.")
            end
            H.RefreshBuy()
        end
    elseif event == "COMMODITY_PRICE_UNAVAILABLE" or event == "COMMODITY_PURCHASE_FAILED" then
        if quote then
            CancelQuote()
            H.Say("Someone got there first, or the price changed. Nothing was bought.", true)
            QueryItem()
            H.RefreshBuy()
        end
    elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
        if quote and item then
            H.Say(("Bought %d %s for %s. It's in the mail."):format(quantity, item.name, ns.MoneyText(quote.total or 0)))
            quote = nil
            SetQuantity(1)
            QueryItem()
        end
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if item and not item.commodity then
            H.Say(("Bought %s. It's in the mail."):format(item.name))
            picked = nil
            QueryItem()
            H.RefreshBuy()
        end
    elseif event == "PLAYER_MONEY" then
        H.RefreshBuy()
    end
end)
