local _, ns = ...

-- The Sell tab: what's in your bags that the auction house takes, and one
-- item's price, number and length of sale. The price starts at the
-- suggestion (Core.lua's ns.PostPrice); this is AuctionMate's own box, so
-- filling it in is safe. Post is always your press.

local H = ns.H
local Call = H.Call
local view = {}
H.AddView("sell", nil)

local bags, panel, competition
local name, icon, facts, warning, emptyText
local qtyBox, qtyLabel, qtyButtons, priceLabel, gold, silver, copper, priceButtons, lengthLabel, lengthButtons, sums, postButton

local entry                  -- what is being sold: an item from Sellable()
local quantity, price = 1, nil
local typed = false          -- the price was changed by hand: leave it be
local lowest, lowestOwn      -- its lowest listing, when known
local lowestOther            -- the lowest of its other endings, when none like it is for sale
local waiting, asked = nil, 0  -- when the look-up went out (nil: none), and how many tries
local unsent                 -- the game ignored the look-up: when to ask again
local unloaded, readAgain = false, 0  -- things whose details the game was still loading, and looks since
local pending                -- waiting for the game's "sure?" answer: what to confirm
local posted                 -- { name, quantity, price, at } until the game says it's up
local dirty = false

local function Duration()
    local value = ns.db.houseLength or tonumber(Call(GetCVar or function() end, "auctionHouseDurationDropdown"))
    return value == 1 and 1 or value == 3 and 3 or 2
end

-- What the list of other listings says when it's empty.
local function Nobody()
    local version = entry and not entry.commodity and ns.VersionKey(entry.itemID, entry.link)
    return version and "Nobody else is selling this version right now." or "Nobody else is selling this right now."
end

local function Locate(bag, slot)
    if not (ItemLocation and ItemLocation.CreateFromBagAndSlot) then return nil end
    local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if location and Call(C_Item.DoesItemExist, location) then return location end
end

local lookedAt
-- Everything in the bags that can be put up, one line per kind.
function ns.Sellable()
    local list, seen = {}, {}
    unloaded = false
    if not (C_Container and C_AuctionHouse and C_AuctionHouse.IsSellItemValid) then return list end
    for bag = 0, 5 do
        for slot = 1, tonumber(Call(C_Container.GetContainerNumSlots, bag)) or 0 do
            local info = Call(C_Container.GetContainerItemInfo, bag, slot)
            local itemID = type(info) == "table" and info.itemID
            if itemID and not info.isBound then
                local location = Locate(bag, slot)
                -- The game calls a thing it hasn't loaded unsellable.
                if C_Item and C_Item.IsItemDataCachedByID and Call(C_Item.IsItemDataCachedByID, itemID) == false then
                    unloaded = true
                    if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
                end
                if location and Call(C_AuctionHouse.IsSellItemValid, location, false) then
                    local status = Call(C_AuctionHouse.GetItemCommodityStatus, location)
                    local commodity = status == (Enum and Enum.ItemCommodityStatus and Enum.ItemCommodityStatus.Commodity or 2)
                    local key = commodity and itemID or (info.hyperlink or itemID)
                    local have = seen[key]
                    if have then
                        have.count = have.count + (tonumber(info.stackCount) or 1)
                    else
                        have = { key = key, itemID = itemID, bag = bag, slot = slot, location = location, commodity = commodity,
                            count = tonumber(info.stackCount) or 1, icon = info.iconFileID, quality = info.quality, link = info.hyperlink,
                            name = (info.hyperlink and info.hyperlink:match("%[(.-)%]")) or info.itemName or ("item " .. itemID) }
                        have.usual = ns.UsualPrice(itemID, info.hyperlink)
                        have.other = not have.usual and ns.OtherVersions(itemID, info.hyperlink) or nil
                        seen[key] = have
                        list[#list + 1] = have
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b)
        local worthA, worthB = (a.usual or a.other or 0) * a.count, (b.usual or b.other or 0) * b.count
        if worthA ~= worthB then return worthA > worthB end
        return a.name < b.name
    end)
    return list
end

local function Vendor(itemID)
    if not (C_Item and C_Item.GetItemInfo) then return nil end
    local info = { pcall(C_Item.GetItemInfo, itemID) }
    return info[1] and tonumber(info[12]) or nil
end

-- The most that can be posted at once.
local function Most()
    if not entry then return 1 end
    local most = tonumber(Call(C_AuctionHouse.GetAvailablePostCount, entry.location))
    return math.max(1, most or entry.count)
end

local function ToGame(value)
    -- Where the game only takes whole silver.
    if C_AuctionHouse.SupportsCopperValues and Call(C_AuctionHouse.SupportsCopperValues) == false then
        return math.max(100, math.ceil(value / 100) * 100)
    end
    return math.max(1, math.floor(value + 0.5))
end

local function ShowPrice()
    local value = price or 0
    gold:SetText(value >= 10000 and tostring(math.floor(value / 10000)) or "")
    silver:SetText(value >= 100 and tostring(math.floor(value / 100) % 100) or "")
    copper:SetText(value > 0 and tostring(value % 100) or "")
end

local function SetPrice(value, byHand)
    price = value and value > 0 and ToGame(value) or nil
    if byHand then typed = true end
    ShowPrice()
    H.Disarm()
    H.RefreshSell()
end

local function ReadPrice()
    local value = (tonumber(gold:GetText()) or 0) * 10000 + (tonumber(silver:GetText()) or 0) * 100 + (tonumber(copper:GetText()) or 0)
    price, typed = value > 0 and value or nil, true
    H.Disarm()
    H.RefreshSell()
end

local function SetQuantity(value)
    quantity = math.max(1, math.min(Most(), math.floor(tonumber(value) or 1)))
    if qtyBox:GetText() ~= tostring(quantity) then qtyBox:SetText(tostring(quantity)) end
    H.Disarm()
    H.RefreshSell()
end

local function Deposit()
    if not entry then return 0 end
    local cost
    if entry.commodity then cost = Call(C_AuctionHouse.CalculateCommodityDeposit, entry.itemID, Duration(), quantity)
    else cost = Call(C_AuctionHouse.CalculateItemDeposit, entry.location, Duration(), quantity) end
    return tonumber(cost) or 0
end

local early = 0              -- quick tries after an ignored look-up
local function Query()
    local itemKey = Call(C_AuctionHouse.GetItemKeyFromItem, entry.location)
    if type(itemKey) ~= "table" then waiting = nil; return end
    waiting = GetTime()
    -- Not SendSellSearchQuery for gear: on Forever its results can't be read
    -- (seen 2026-12-02: no ITEM_SEARCH_RESULTS_UPDATED, with plenty for sale).
    if C_AuctionHouse.GetItemKeyInfo then pcall(C_AuctionHouse.GetItemKeyInfo, itemKey) end
    local before = H.sentCount
    pcall(C_AuctionHouse.SendSearchQuery, itemKey, entry.commodity and {} or H.ItemSorts(), true)
    unsent = H.sentCount == before and early < 6 and GetTime() + 0.5 or nil
end

-- Where the item being sold was in the list, kept so selling it all
-- doesn't send the controller's cursor back to the top (Nedd__ on
-- CurseForge, 2026-12-08): it goes to the item now in that place.
local lastAt

function H.PickSell(chosen)
    entry, typed, lowest, lowestOwn, lowestOther, pending = chosen, false, nil, nil, nil, nil
    if chosen and bags then
        for index, candidate in ipairs(bags.items or {}) do if candidate == chosen then lastAt = index end end
    end
    H.Disarm()
    price = nil
    waiting, asked, unsent, early = nil, 0, nil, 0
    if entry then
        quantity = entry.commodity and math.min(entry.count, Most()) or 1
        qtyBox:SetText(tostring(quantity))
        -- Something to start from until the answer comes.
        price = entry.usual and ToGame(entry.usual) or nil
        ShowPrice()
        Query()
        competition:SetItems({}, "Looking up what's for sale...")
    end
    bags:Refresh()
    H.RefreshSell()
    -- Nothing to post at yet, only what other versions cost: the cursor goes
    -- to Like others, not to a greyed-out Post.
    if entry then H.PadRefresh(not price and entry.other and priceButtons.usual or postButton) end
end

-- Something right-clicked in the bags.
function H.SellLocation(location)
    if type(location) ~= "table" or not location.GetBagAndSlot then return end
    local bag, slot = Call(location.GetBagAndSlot, location)
    if not bag then return end
    H.ShowTab("sell")
    local info = Call(C_Container.GetContainerItemInfo, bag, slot)
    local itemID, link = info and info.itemID, info and info.hyperlink
    for _, candidate in ipairs(bags.items) do
        if (candidate.commodity and candidate.itemID == itemID) or (not candidate.commodity and candidate.key == (link or itemID)) then
            H.PickSell(candidate)
            return
        end
    end
end

-- What's worrying about a price, or nil.
function ns.PriceWorry(itemID, each, link)
    if not (ns.db.warn and each and each > 0) then return nil end
    local vendor, usual = Vendor(itemID), ns.UsualPrice(itemID, link)
    if vendor and vendor > 0 and each * 0.95 < vendor then
        return "A vendor pays more: " .. ns.MoneyText(vendor) .. " each."
    elseif usual and each < usual * 0.5 then
        return "That's under half the usual price."
    end
end

-- Why nothing can be posted this moment: a post sent while the game fetches
-- every price was lost (1 Jan 2027).
local function Busy()
    return ns.PriceState().fetching and "Reading prices, one moment..." or nil
end

local function Owned(itemID)
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    return get and tonumber(Call(get, itemID)) or nil
end

local busyShown      -- what the Post button last said about it
function H.RefreshSell()
    if not panel then return end
    local on = entry ~= nil
    panel.body:SetShown(on)
    competition.frame:SetShown(on)
    emptyText:SetShown(not on)
    if not on then return end
    icon:SetTexture(entry.icon)
    name:SetText(entry.name)
    name:SetTextColor(H.QualityColor(entry.quality))
    local parts = {}
    if waiting then parts[#parts + 1] = "Looking up the lowest..."
    elseif lowest then parts[#parts + 1] = "Lowest now " .. ns.MoneyText(lowest) .. (lowestOwn and " (yours)" or "")
    elseif lowestOther then parts[#parts + 1] = "None like this for sale, other versions from " .. ns.MoneyText(lowestOther)
    elseif not entry.commodity and ns.VersionKey(entry.itemID, entry.link) then parts[#parts + 1] = "None like this for sale"
    else parts[#parts + 1] = "None for sale now" end
    local usual, source, days, seen = ns.UsualPrice(entry.itemID, entry.link)
    local other = not usual and (lowestOther or entry.other) or nil
    if other and not lowestOther then parts[#parts + 1] = "other versions from " .. ns.MoneyText(other) end
    if usual then parts[#parts + 1] = ns.PriceWord(source, days, false, seen) .. " " .. ns.MoneyText(usual) end
    facts:SetText(table.concat(parts, "   "))
    local most = Most()
    qtyLabel:SetText(("How many, of %d"):format(most))
    local choice = Duration()
    for index, button in ipairs(lengthButtons) do
        button.fill:SetColorTexture(index == choice and 0.42 or 0.16, index == choice and 0.30 or 0.12, index == choice and 0.14 or 0.08, 1)
    end
    local suggestion = ns.PostPrice(lowest, lowestOwn)
    priceButtons.suggest:Allow(suggestion ~= nil)
    priceButtons.usual:Allow(usual ~= nil or other ~= nil)
    priceButtons.usual:SetLabel(other and "Like others" or (days and days >= 2 or not usual) and "Usual" or "Last seen")
    busyShown = not posted and Busy() or nil
    if price then
        local total, deposit = price * quantity, Deposit()
        sums:SetText(("You get %s when sold   (deposit %s)"):format(ns.MoneyText(total * 0.95), ns.MoneyText(deposit)))
        local worry = ns.PriceWorry(entry.itemID, price, entry.link)
        warning:SetText(worry or "")
        local label
        if pending then label = "The game asks: sure? Post anyway"
        elseif H.Armed(postButton, entry.key) then label = "Sure? Post anyway"
        elseif posted then label = "Posting..."
        elseif busyShown then label = busyShown
        else label = quantity > 1 and ("Post %d at %s each"):format(quantity, ns.MoneyText(price)) or ("Post at " .. ns.MoneyText(price)) end
        postButton:SetLabel(label)
        postButton:Allow(not posted and not busyShown and not (GetMoney and (tonumber(Call(GetMoney)) or 0) < deposit))
        if GetMoney and (tonumber(Call(GetMoney)) or 0) < deposit then warning:SetText("You can't pay the deposit.") end
    else
        sums:SetText(other and "Give it a price, or press Like others." or "Give it a price.")
        warning:SetText("")
        postButton:SetLabel("Post")
        postButton:Allow(false)
    end
end

-- Puts it up for sale; only ever from the Post button's press.
function H.PressPost()
    if not (entry and price) or posted then return end
    if Busy() then H.RefreshSell(); return end
    -- The game's own window doesn't send one now either: it would be lost.
    if Call(C_AuctionHouse.IsThrottledMessageSystemReady) == false then
        H.Say("The auction house is busy. Press Post again in a moment.", true)
        return
    end
    if not Call(C_Item.DoesItemExist, entry.location) then H.RefreshBags(); return end
    if pending then
        local doing = pending
        pending = nil
        local ok
        if doing.commodity then ok = pcall(C_AuctionHouse.ConfirmPostCommodity, doing.location, doing.length, doing.quantity, doing.price)
        else ok = pcall(C_AuctionHouse.ConfirmPostItem, doing.location, doing.length, doing.quantity, nil, doing.price) end
        if ok then posted = { name = entry.name, quantity = doing.quantity, price = doing.price, at = GetTime(), itemID = entry.itemID, had = Owned(entry.itemID) } end
        H.RefreshSell()
        return
    end
    if ns.PriceWorry(entry.itemID, price, entry.link)
            and not H.Arm(postButton, entry.key, "Sure? Post anyway", H.RefreshSell) then return end
    local length, had = Duration(), Owned(entry.itemID)
    local ok, needsConfirm
    if entry.commodity then ok, needsConfirm = pcall(C_AuctionHouse.PostCommodity, entry.location, length, quantity, price)
    else ok, needsConfirm = pcall(C_AuctionHouse.PostItem, entry.location, length, quantity, nil, price) end
    if not ok then
        H.Say("The game didn't take that. Nothing was posted.", true)
    elseif needsConfirm then
        pending = { commodity = entry.commodity, location = entry.location, length = length, quantity = quantity, price = price }
    else
        posted = { name = entry.name, quantity = quantity, price = price, at = GetTime(), itemID = entry.itemID, had = had }
    end
    H.RefreshSell()
end

-- The bag row the controller's cursor should be on: the item at that place
-- in the list, or the nearest one below it (a heading is passed over).
local function RowAt(index)
    if not (bags and index) then return nil end
    local count = #(bags.items or {})
    if count == 0 then return nil end
    index = math.min(index, count)
    for i = index, count do
        local item = bags.items[i]
        if item and not item.head then return bags.rows[i] end
    end
    for i = index - 1, 1, -1 do
        local item = bags.items[i]
        if item and not item.head then return bags.rows[i] end
    end
end
H.SellRowAt = RowAt

function H.RefreshBags()
    if not bags then return end
    dirty = false
    local list = ns.Sellable()
    local key = entry and entry.key
    local at
    for index, candidate in ipairs(list) do if candidate.key == key then at = index end end
    bags:SetItems(list, "Nothing in your bags can be put up for auction.", true)
    if key and at then
        entry = list[at]
        lastAt = at
        if quantity > Most() then SetQuantity(Most()) end
        bags:Refresh()
    elseif key then
        entry = nil
        competition:SetItems({}, "")
        H.RefreshSell()
        H.PadRefresh(RowAt(lastAt) or bags.rows[1])
        return
    end
    H.RefreshSell()
    -- Still in your bags (part of a stack sold): the cursor stays on it.
    H.PadRefresh(at and RowAt(at) or nil)
end

-- The game says it's up: say so, and on to the next thing.
local function Done()
    local was = posted
    posted = nil
    local what = "Up for sale: " .. was.name .. (was.quantity > 1 and (" x" .. was.quantity) or "")
    local at = "at " .. ns.MoneyText(was.price) .. (was.quantity > 1 and " each" or "") .. "."
    H.Say(what .. " " .. at, false, what .. "\n" .. at)
    -- Your own listing isn't a market price: noting it made the usual price
    -- follow your undercut down a little every day you sold.
    dirty = true
    H.RefreshSell()
end

local function ReadCompetition(itemID, itemKey)
    local list = {}
    if entry.commodity then
        for i = 1, math.min(tonumber(Call(C_AuctionHouse.GetNumCommoditySearchResults, itemID)) or 0, 40) do
            local info = Call(C_AuctionHouse.GetCommoditySearchResultInfo, itemID, i)
            if type(info) == "table" and tonumber(info.unitPrice) then
                list[#list + 1] = { price = info.unitPrice, count = tonumber(info.quantity) or 1, mine = info.containsOwnerItem }
            end
        end
    elseif itemKey then
        for i = 1, math.min(tonumber(Call(C_AuctionHouse.GetNumItemSearchResults, itemKey)) or 0, 40) do
            local info = Call(C_AuctionHouse.GetItemSearchResultInfo, itemKey, i)
            if type(info) == "table" and tonumber(info.buyoutAmount) then
                list[#list + 1] = { price = info.buyoutAmount, count = tonumber(info.quantity) or 1, mine = info.containsOwnerItem or info.containsAccountItem,
                    link = info.itemLink }
            end
        end
    end
    return list
end

local function Answer(itemID, itemKey)
    if not (entry and entry.itemID == itemID) then return end
    waiting = nil
    local list = ReadCompetition(itemID, itemKey)
    local version = not entry.commodity and ns.VersionKey(itemID, entry.link) or nil
    lowest, lowestOwn, lowestOther = ns.ReadLowest(itemID, itemKey, entry.link)
    if lowest then lowestOther = nil end
    if version then
        for _, other in ipairs(list) do other.different = ns.VersionKey(itemID, other.link) ~= version end
        ns.NoteVersions(itemID, list)
    elseif lowest and not lowestOwn then
        ns.NotePrice(itemID, lowest)
    end
    entry.usual = ns.UsualPrice(itemID, entry.link) or entry.usual
    if entry.usual then entry.other = nil end
    bags:Refresh()
    competition:SetItems(list, Nobody())
    local suggestion = ns.PostPrice(lowest, lowestOwn)
    if suggestion and not typed then
        price = ToGame(suggestion)
        ShowPrice()
        H.Disarm()
    end
    H.RefreshSell()
end

----------------------------------------------------------------------------
-- Building it
----------------------------------------------------------------------------

function view.build(_, parent)
    bags = H.List(parent, {
        icon = true, nameTitle = "In your bags", wrapName = true,
        columns = {
            { key = "count", title = "Have", width = 40 },
            { key = "worth", title = "Usual, each", width = 112 },
        },
        fill = function(row, candidate)
            row.icon:SetTexture(candidate.icon)
            row.name:SetText(candidate.name)
            row.name:SetTextColor(H.QualityColor(candidate.quality))
            row.count:SetText(tostring(candidate.count))
            -- Grey: only other endings of it have been seen.
            local worth = candidate.usual or candidate.other
            row.worth:SetText(worth and ((candidate.usual and "" or "from ") .. ns.MoneyText(worth)) or "")
            local shade = candidate.usual and 1 or 0.6
            row.worth:SetTextColor(shade, shade, shade)
        end,
        chosen = function(candidate) return entry and candidate.key == entry.key end,
        click = function(candidate) H.PickSell(candidate) end,
        tip = function(candidate, row) H.Tip(row, function(tip) tip:SetBagItem(candidate.bag, candidate.slot) end) end,
    })
    bags.frame:SetPoint("TOPLEFT", 0, 0)
    bags.frame:SetPoint("BOTTOMLEFT", 0, 0)
    bags.frame:SetWidth(424)

    panel = H.Panel(parent)
    panel:SetPoint("TOPLEFT", 432, 0)
    panel:SetPoint("BOTTOMRIGHT", 0, 0)
    emptyText = H.Text(panel, "GameFontHighlight", "CENTER")
    emptyText:SetPoint("TOPLEFT", 30, -60)
    emptyText:SetPoint("TOPRIGHT", -30, -60)
    emptyText:SetText("Choose something from your bags to sell.\n\nThe dearest things are at the top.")
    emptyText:SetTextColor(0.7, 0.7, 0.7)
    local body = CreateFrame("Frame", nil, panel)
    body:SetAllPoints()
    panel.body = body

    icon = body:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 10, -10)
    icon:SetSize(36, 36)
    name = H.Text(body, "GameFontNormalLarge")
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    name:SetWidth(402)
    name:SetWordWrap(false)
    facts = H.Text(body, "GameFontHighlight")
    facts:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
    facts:SetWidth(402)
    facts:SetWordWrap(false)

    qtyLabel = H.Text(body, "GameFontHighlight")
    qtyBox = H.Box(body, 60, true, 5)
    qtyBox:SetJustifyH("CENTER")
    qtyBox:SetScript("OnTextChanged", function(self, byHand) if byHand and tonumber(self:GetText()) then SetQuantity(self:GetText()) end end)
    qtyButtons = {
        H.Button(body, "-10", 42, function() SetQuantity(quantity - 10) end),
        H.Button(body, "-1", 42, function() SetQuantity(quantity - 1) end),
        H.Button(body, "+1", 42, function() SetQuantity(quantity + 1) end),
        H.Button(body, "+10", 42, function() SetQuantity(quantity + 10) end),
        H.Button(body, "All", 42, function() SetQuantity(Most()) end),
    }

    priceLabel = H.Text(body, "GameFontHighlight")
    priceLabel:SetText("Price each")
    local function MoneyBox(width, letters, coin)
        local box = H.Box(body, width, true, letters)
        box:SetScript("OnTextChanged", function(_, byHand) if byHand then ReadPrice() end end)
        box.coin = H.Text(body, "GameFontHighlight")
        box.coin:SetPoint("LEFT", box, "RIGHT", 3, 0)
        box.coin:SetText(coin)
        return box
    end
    gold, silver, copper = MoneyBox(62, 6, "|cffffd700g|r"), MoneyBox(40, 2, "|cffc7c7cfs|r"), MoneyBox(40, 2, "|cffeda55fc|r")
    local order = { gold, silver, copper }
    for index, box in ipairs(order) do
        box:SetScript("OnTabPressed", function() (order[index + 1] or qtyBox):SetFocus() end)
    end
    qtyBox:SetScript("OnTabPressed", function() gold:SetFocus() end)
    priceButtons = {
        suggest = H.Button(body, "Suggested", 90, function()
            local suggestion = ns.PostPrice(lowest, lowestOwn)
            if suggestion then SetPrice(suggestion); typed = false end
        end),
        usual = H.Button(body, "Usual", 64, function()
            local usual = entry and (ns.UsualPrice(entry.itemID, entry.link) or lowestOther or entry.other)
            if usual then SetPrice(usual, true) end
        end),
        down = H.Button(body, "-5%", 48, function() if price then SetPrice(math.min(price - 1, math.floor(price * 0.95)), true) end end),
        up = H.Button(body, "+5%", 48, function() if price then SetPrice(math.max(price + 1, math.ceil(price * 1.05)), true) end end),
    }

    lengthLabel = H.Text(body, "GameFontHighlight")
    lengthLabel:SetText("For")
    lengthButtons = {}
    for index, text in ipairs({ AUCTION_DURATION_ONE or "Short", AUCTION_DURATION_TWO or "Medium", AUCTION_DURATION_THREE or "Long" }) do
        lengthButtons[index] = H.Button(body, text, 92, function()
            ns.db.houseLength = index
            H.RefreshSell()
        end)
    end

    sums = H.Text(body, "GameFontHighlight")
    sums:SetWordWrap(false)
    warning = H.Text(body, "GameFontNormal")
    warning:SetTextColor(1, 0.4, 0.35)
    warning:SetWordWrap(false)
    postButton = H.Button(body, "Post", 300, function() H.PressPost() end, "go")
    H.PadGlyph(postButton, 1)
    postButton.tall, postButton.fixed = true, true

    competition = H.List(body, {
        nameTitle = "For sale now",
        columns = { { key = "count", title = "How many", width = 80 }, { key = "who", title = "", width = 120 } },
        fill = function(row, other)
            row.name:SetText(ns.MoneyText(other.price))
            row.count:SetText(tostring(other.count))
            row.who:SetText(other.mine and "|cff66ccffyours|r" or other.different and "|cff999999other version|r" or "")
        end,
        click = function(other) SetPrice(other.mine and other.price or ns.PostPrice(other.price) or other.price, true) end,
        tip = function(other, row)
            H.Tip(row, function(tip)
                if other.link then tip:SetHyperlink(other.link) else tip:SetText("Press to price yours against this one") end
                if other.link then tip:AddLine("Press to price yours against this one.", 0.4, 0.9, 0.4, true) end
            end)
        end,
    })

    H.OnLayout(function(M)
        local y, gap = -56, M.button + (H.IsRoomy() and 8 or 10)
        local function Row(label, parts, spacing)
            label:ClearAllPoints()
            label:SetPoint("LEFT", body, "TOPLEFT", 12, y - M.button / 2)
            local last
            for _, part in ipairs(parts) do
                part:ClearAllPoints()
                if last then part:SetPoint("LEFT", last, "RIGHT", spacing(last), 0)
                else part:SetPoint("TOPLEFT", body, "TOPLEFT", 134, y) end
                last = part
            end
            y = y - gap
        end
        local function Four() return 4 end
        Row(qtyLabel, { qtyButtons[1], qtyButtons[2], qtyBox, qtyButtons[3], qtyButtons[4], qtyButtons[5] }, Four)
        Row(priceLabel, { gold, silver, copper }, function() return 16 end)
        priceButtons.suggest:ClearAllPoints()
        priceButtons.suggest:SetPoint("LEFT", copper, "RIGHT", 20, 0)
        priceButtons.usual:ClearAllPoints()
        priceButtons.usual:SetPoint("TOPLEFT", body, "TOPLEFT", 134, y)
        priceButtons.down:ClearAllPoints()
        priceButtons.down:SetPoint("LEFT", priceButtons.usual, "RIGHT", 4, 0)
        priceButtons.up:ClearAllPoints()
        priceButtons.up:SetPoint("LEFT", priceButtons.down, "RIGHT", 4, 0)
        y = y - gap
        Row(lengthLabel, lengthButtons, Four)
        sums:ClearAllPoints()
        sums:SetPoint("TOPLEFT", body, "TOPLEFT", 12, y)
        sums:SetPoint("TOPRIGHT", body, "TOPRIGHT", -10, y)
        y = y - 18
        warning:ClearAllPoints()
        warning:SetPoint("TOPLEFT", body, "TOPLEFT", 12, y)
        warning:SetPoint("TOPRIGHT", body, "TOPRIGHT", -10, y)
        y = y - 20
        postButton:ClearAllPoints()
        postButton:SetPoint("TOPLEFT", body, "TOPLEFT", 12, y)
        postButton:SetPoint("TOPRIGHT", body, "TOPRIGHT", -12, y)
        y = y - M.button - 10 - 8
        competition.frame:ClearAllPoints()
        competition.frame:SetPoint("TOPLEFT", body, "TOPLEFT", 8, y)
        competition.frame:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -8, 8)
    end)
end

-- For a new player (PadHints.lua).
H.AddTips("sell", {
    { id = "sell-pick", text = "Choose something from your bags. The price is filled in for you, from what others ask.", at = function() return bags.frame end },
    { id = "sell-post", text = "{Y} puts it up for sale. You can change the price and how many first.",
        mouse = "Post puts it up for sale. You can change the price and how many first.", at = function() return postButton end, when = function() return postButton:IsVisible() end },
})

function view.show() readAgain = 0; H.RefreshBags() end
function view.target() return bags and bags.rows[1] end
function view.back()
    if entry then H.PickSell(nil); H.PadRefresh(bags.rows[1]); return true end
end
function view.hide() entry, posted, pending = nil, nil, nil end
function view.tick()
    if dirty and not posted then H.RefreshBags() end
    -- Things that weren't loaded when the list was read: look again, for a while.
    if unloaded and not posted and readAgain < 20 and GetTime() - (lookedAt or 0) > 0.5 then
        readAgain, lookedAt = readAgain + 1, GetTime()
        local was = #bags.items
        local list = ns.Sellable()
        if #list ~= was or not unloaded then H.RefreshBags() end
    end
    -- The game drops a look-up now and then (too many at once): ask again.
    if waiting and entry and unsent and GetTime() >= unsent then
        early = early + 1
        Query()
    elseif waiting and entry and GetTime() - waiting > 4 then
        asked = asked + 1
        if asked <= 3 then
            Query()
        else
            waiting = nil
            competition:SetItems({}, "The auction house isn't answering for this one, so others may be selling it for less. Choose it again to retry.")
            H.RefreshSell()
        end
    end
    if entry and not posted and busyShown ~= Busy() then H.RefreshSell() end
    if posted and GetTime() - posted.at > 8 then
        local was, now = posted, Owned(posted.itemID)
        posted = nil
        -- Still all in your bags: it isn't up, so nothing to check first.
        if was.had and now and now >= was.had and not was.multi then
            H.Say("Not posted: the auction house didn't answer. Press Post again.", true)
        else
            H.Say("The auction house didn't answer. Look in My auctions before you post it again.", true)
        end
        dirty = true
        H.RefreshSell()
    end
end
do
    local target = H.View("sell")
    for key, value in pairs(view) do target[key] = value end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "BAG_UPDATE_DELAYED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_NEW_RESULTS_RECEIVED", "AUCTION_HOUSE_AUCTION_CREATED",
        "AUCTION_HOUSE_POST_WARNING", "AUCTION_HOUSE_POST_ERROR", "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_MULTISELL_START", "AUCTION_MULTISELL_UPDATE", "AUCTION_MULTISELL_FAILURE",
        "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event, arg, arg2)
    if not (ns.db and bags and H.Frame() and H.Frame():IsShown()) then return end
    if event == "BAG_UPDATE_DELAYED" then
        dirty = true
    elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then
        -- The game lost something, maybe this: two more seconds, not eight.
        if posted and not posted.multi then posted.at = math.min(posted.at, GetTime() - 6) end
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        ns.Try("SellAnswer", Answer, arg)
    elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
        if type(arg) == "table" then ns.Try("SellAnswer", Answer, arg.itemID, arg) end
    elseif event == "AUCTION_HOUSE_NEW_RESULTS_RECEIVED" then
        -- Maybe all the game answers with none of it for sale. Only when it
        -- says it has the results: "nobody else" must never be a guess.
        local of = waiting
        if of and entry and type(arg) == "table" and arg.itemID == entry.itemID and C_Timer and C_Timer.After then
            C_Timer.After(0.7, function()
                if waiting == of and Call(C_AuctionHouse.HasSearchResults, arg) then ns.Try("SellAnswer", Answer, arg.itemID, arg) end
            end)
        end
    elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
        -- Several of one item go up one at a time (the multisell events).
        if posted and not posted.multi then Done() end
    elseif event == "AUCTION_MULTISELL_START" then
        if posted then posted.multi, posted.at = true, GetTime() end
    elseif event == "AUCTION_MULTISELL_UPDATE" then
        if posted then
            posted.multi, posted.at = true, GetTime()
            H.Say(("Putting up %s of %s..."):format(tostring(arg), tostring(arg2)))
            if arg == arg2 then Done() end
        end
    elseif event == "AUCTION_HOUSE_POST_WARNING" then
        -- The game's own "sure?" box speaks for its own window; ours asks on
        -- the Post button.
        if pending and C_Timer and C_Timer.After then
            C_Timer.After(0, function() if StaticPopup_Hide then pcall(StaticPopup_Hide, "AUCTION_HOUSE_POST_WARNING") end end)
            H.Say("The game says this price is unusually low. Press Post again if you're sure.", true)
        end
    else
        if posted or pending then
            posted, pending = nil, nil
            if event ~= "AUCTION_HOUSE_SHOW_ERROR" then H.Say("The auction house didn't take that.", true) end
            dirty = true
            H.RefreshSell()
        end
    end
end)
