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
local amountBox, amountLabel, totalText, buyButton, bidButton, noteText, forYou
local minus10, minus1, plus1, plus10

local open = {}              -- category -> opened out
local chosenKind             -- the category in force, or nil for everything
local sortBy = "price"       -- price, name, have or level
local atHome = true          -- the starting list is up, not a search
local drilling = false       -- opening up kinds: leave the controller there
local filterPanel, filterButton
local browsing = false       -- waiting for a search's answer
local lastSearch = ""
local item                   -- { itemKey, itemID, name, commodity }, while one is open
local listed = {}            -- its listings
local picked                 -- the chosen listing (not stackable goods)
local quantity = 1
local quote                  -- { state = "asking"/"ready"/"paying", total, at }

local SORTS = { "price", "name", "have", "level" }
local SORT_LABEL = { price = "Sort: cheapest", name = "Sort: name", have = "Sort: most", level = "Sort: level" }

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

-- The game's own filters, kept as its window keeps them: every quality
-- unless unticked, and "only" filters when ticked.
local filtersOff   -- searching for one named thing (H.SearchFor): no filters, yours are kept
local function Filters()
    if filtersOff then return filtersOff end
    local store = type(ns.db.houseFilters) == "table" and ns.db.houseFilters or {}
    ns.db.houseFilters = store
    store.on = type(store.on) == "table" and store.on or {}
    return store
end
local function FilterOn(filter)
    local on = Filters().on[filter]
    if on ~= nil then return on end
    local standard
    if type(AUCTION_HOUSE_DEFAULT_FILTERS) == "table" then standard = AUCTION_HOUSE_DEFAULT_FILTERS[filter] end
    if standard ~= nil then return standard end
    return filter >= 6 and filter <= 12
end
local function FilterGroups()
    local groups = Call(C_AuctionHouse.GetFilterGroups)
    if type(groups) == "table" and #groups > 0 then return groups end
    return { { category = 0, filters = { 2 } }, { category = 2, filters = { 6, 7, 8, 9, 10, 11 } } }
end
local function FilterList()
    local list = {}
    for _, group in ipairs(FilterGroups()) do
        for _, filter in ipairs(group.filters or {}) do if FilterOn(filter) then list[#list + 1] = filter end end
    end
    return list
end
-- How many are set away from the usual.
function H.FiltersSet()
    local store, count = Filters(), 0
    for _, group in ipairs(FilterGroups()) do
        for _, filter in ipairs(group.filters or {}) do
            local on = store.on[filter]
            if on ~= nil then
                store.on[filter] = nil
                if FilterOn(filter) ~= on then count = count + 1; store.on[filter] = on end
            end
        end
    end
    if (store.low or 0) > 0 or (store.high or 0) > 0 then count = count + 1 end
    return count
end
function H.RefreshFilters()
    if not filterButton then return end
    local count = H.FiltersSet()
    filterButton:SetLabel(count > 0 and ("Filters (%d)"):format(count) or "Filters")
    filterButton.label:SetTextColor(1, count > 0 and 0.82 or 1, count > 0 and 0.3 or 1)
    if filterPanel and filterPanel.Update then filterPanel:Update() end
end

-- The starting list: what's still to buy on your shopping lists, then
-- what you looked at lately.
local function Looked()
    local key = ns.RealmKey()
    ns.db.looked = type(ns.db.looked) == "table" and ns.db.looked or {}
    ns.db.looked[key] = ns.db.looked[key] or {}
    return ns.db.looked[key]
end
local function Remember(entry)
    local list, key = Looked(), entry.itemKey
    if not entry.name or entry.name == "Loading..." then return end
    for index = #list, 1, -1 do if list[index].name == entry.name then table.remove(list, index) end end
    table.insert(list, 1, { name = entry.name, quality = entry.quality, icon = entry.icon, commodity = entry.commodity,
        key = { itemID = key.itemID, itemLevel = key.itemLevel, itemSuffix = key.itemSuffix, battlePetSpeciesID = key.battlePetSpeciesID } })
    while #list > 12 do table.remove(list) end
end
function H.HomeList()
    local list = {}
    for _, shopping in ipairs(type(ns.db.lists) == "table" and ns.db.lists or {}) do
        local first = true
        for _, wanted in ipairs(shopping.items) do
            local need, _, each = ns.StillNeeded(wanted)
            if need > 0 then
                if first then list[#list + 1] = { head = "Still to buy: " .. shopping.name }; first = false end
                list[#list + 1] = { find = wanted.name, itemID = wanted.id, name = wanted.name, need = need, price = each or 0,
                    icon = wanted.id and C_Item and Call(C_Item.GetItemIconByID, wanted.id),
                    quality = wanted.id and C_Item and Call(C_Item.GetItemQualityByID, wanted.id) }
            end
        end
    end
    for index, seen in ipairs(Looked()) do
        if index == 1 then list[#list + 1] = { head = "Looked at lately" } end
        list[#list + 1] = { itemKey = seen.key, itemID = seen.key.itemID, name = seen.name, quality = seen.quality, icon = seen.icon,
            commodity = seen.commodity, seen = true, price = ns.UsualPrice(seen.key.itemID) or 0 }
    end
    return list
end
local function ShowHome(keep)
    local list = H.HomeList()
    results:SetItems(list, "Type a name and press Search, or choose a kind of thing on the left.\n\nWhat's still to buy on your shopping lists, and what you looked at lately, will show here.", keep)
    results.heads.price:SetText("Last price, each")
    results.heads.against:SetText("")
    results.heads.have:SetText("Need")
    H.PadRefresh()
end
function H.Home()
    chosenKind, lastSearch, browsing, atHome = nil, "", false, true
    open = {}
    H.DropSearch()
    if searchBox then searchBox:SetText("") end
    H.RefreshKinds()
    if kinds then kinds:ScrollTo(0) end
    H.CloseItem(true)
    H.Say("")
    ShowHome()
end

-- The game takes one question at a time. Asked again before it is ready, it
-- may drop the newer one without a word, and the older one's answer would
-- show under the newer one's name. So the latest waits here for its turn.
local held, sentQuery, sentAt, resent
local function GameReady()
    return Call(C_AuctionHouse.IsThrottledMessageSystemReady) ~= false
end

local function SendHeld()
    if not held or not GameReady() then return true end
    sentQuery, sentAt, held = held, GetTime(), nil
    if pcall(C_AuctionHouse.SendBrowseQuery, sentQuery) then return true end
    sentQuery, browsing = nil, false
    results:SetItems({}, "The auction house didn't take that search. Try again in a moment.")
    return false
end

-- The level a character needs to use an item, or nil (none, or the game
-- hasn't loaded the item yet).
function H.NeedsLevel(itemID)
    if not (itemID and C_Item and C_Item.GetItemInfo) then return nil end
    local ok, name, _, _, _, minLevel = pcall(C_Item.GetItemInfo, itemID)
    minLevel = ok and name and tonumber(minLevel)
    if minLevel and minLevel > 1 then return minLevel end
end

-- Full item links by name, from auctions seen, so the browse list's
-- tooltip can show the whole item ("of Healing" stats included).
local MAX_LINKS = 300
function H.RememberLink(link)
    if not (ns.db and type(link) == "string") then return end
    local name = link:match("|h%[(.-)%]|h")
    if not name or name == "" then return end
    local links = type(ns.db.linkByName) == "table" and ns.db.linkByName or {}
    ns.db.linkByName = links
    if not links[name] then
        links.count = (tonumber(links.count) or 0) + 1
        if links.count > MAX_LINKS then links = { count = 1 }; ns.db.linkByName = links end
    end
    links[name] = link
end
function H.KnownLink(name, itemID)
    local links = ns.db and type(ns.db.linkByName) == "table" and ns.db.linkByName
    local link = links and type(name) == "string" and links[name]
    -- Or one of your characters has one (AltGlance keeps their links).
    if type(link) ~= "string" and itemID and type(AltGlanceDB) == "table" and type(AltGlanceDB.itemLinks) == "table" then
        local theirs = AltGlanceDB.itemLinks[itemID]
        if type(theirs) == "string" and theirs:find("|h[" .. tostring(name) .. "]|h", 1, true) then link = theirs end
    end
    if type(link) ~= "string" then return nil end
    if itemID and not link:find("item:" .. itemID .. ":", 1, true) then return nil end
    return link
end

local plainName, wanted, wantedSay   -- see H.SearchFor
-- Starts a search: words (may be empty) within the chosen kind.
function H.Search(words, named)
    if not ns.AuctionOpen() then return false end
    filtersOff = named and { on = {} } or nil
    wanted, wantedSay = nil, nil
    if not named then H.gift = nil end   -- your own search: no longer for somebody else
    H.RefreshFilters()
    words = (words or ""):match("^%s*(.-)%s*$")
    local filters = {}
    for _, filter in ipairs(chosenKind and chosenKind.filters or {}) do
        filters[#filters + 1] = { classID = filter.classID, subClassID = filter.subClassID, inventoryType = filter.inventoryType }
    end
    lastSearch, atHome, plainName = words, false, nil
    if filterPanel then filterPanel:Hide() end
    results.heads.price:SetText("From, each")
    results.heads.against:SetText("Against usual")
    results.heads.have:SetText("For sale")
    H.CloseItem(true)
    browsing = true
    results:SetItems({}, "Searching...")
    H.Say("")
    local set = Filters()
    sentQuery, resent = nil, 0
    held = {
        searchString = words, sorts = Sorts(), filters = FilterList(), itemClassFilters = filters,
        minLevel = set.low or 0, maxLevel = set.high or 0,
    }
    return SendHeld()
end

function H.DropSearch() held, sentQuery = nil, nil end

-- From a shopping list: search for a name on this tab. `plain`: what to
-- search for instead when that finds nothing (a random ending's own name
-- without the ending). `was`: { key, price }, what it cost when prices were
-- read: says so when that has changed. Your filters don't count here: they
-- would hide the very thing you asked for.
function H.SearchFor(name, itemID, plain, was)
    chosenKind = nil
    H.ShowTab("buy")
    searchBox:SetText(name or "")
    H.RefreshKinds()
    local sent = H.Search(name, true)
    plainName = plain ~= name and plain or nil
    wanted = was and { key = was.key, price = was.price, name = name, itemID = itemID } or nil
    H.gift = was and was.gift or nil
    return sent
end

-- Shopping for another of your characters (Upgrades): H.gift = { char, id,
-- name, slot }. Whom a tooltip here is about: that character, or nil: you.
function H.TipFor(itemID)
    local tab = H.Current()
    if tab == "gear" then return H.GearFor and H.GearFor() or nil end
    if tab == "buy" and H.gift and H.gift.id == itemID then return H.gift.char end
end

-- The results as rows; `from`: only these results (a new page), else all
-- the game has for the search.
local function ReadResults(from)
    local list = {}
    for _, result in ipairs(from or Call(C_AuctionHouse.GetBrowseResults) or {}) do
        local key = result.itemKey
        if type(key) == "table" and ns.Usable(key.itemID) then
            local info = H.KeyInfo(key)
            list[#list + 1] = {
                itemKey = key, itemID = key.itemID, price = tonumber(result.minPrice) or 0,
                have = tonumber(result.totalQuantity) or 0, mine = result.containsOwnerItem,
                name = info and info.itemName or (C_Item and Call(C_Item.GetItemNameByID, key.itemID)) or "Loading...",
                quality = info and info.quality, icon = info and info.iconFileID,
                commodity = info and info.isCommodity,
            }
        end
    end
    H.SortHere(list)
    return list
end

-- The sorts the game can't do: most for sale, or the level needed to use
-- it (highest first; cheapest first within a level; no level last).
function H.SortHere(list)
    if sortBy == "have" then
        table.sort(list, function(a, b) return a.have > b.have end)
    elseif sortBy == "level" then
        for _, entry in ipairs(list) do entry.need = H.NeedsLevel(entry.itemID) or 0 end
        table.sort(list, function(a, b)
            if a.need ~= b.need then return a.need > b.need end
            if a.price ~= b.price then return a.price < b.price end
            return tostring(a.name) < tostring(b.name)
        end)
    end
end
H.SortBy = function(key) if key then sortBy = key end return sortBy end

local function FullResults()
    return Call(C_AuctionHouse.HasFullBrowseResults) ~= false
end

local shown   -- the rows on screen for this search, so a new page only reads its own results

-- keep: leave the list where it is; added: the game's new page of results
-- (only those are read, and added to the rows already shown).
function H.ShowResults(keep, added)
    if not results then return end
    if atHome then ShowHome(keep); return end
    -- Until the answer comes the game still has the last search's results.
    local list
    if browsing then
        list, shown = {}, nil
    elseif type(added) == "table" and shown then
        list = {}
        for i, row in ipairs(shown) do list[i] = row end
        for _, row in ipairs(ReadResults(added)) do list[#list + 1] = row end
        H.SortHere(list)
    else
        list = ReadResults()
    end
    if not browsing then shown = list end
    if #list == 0 and not browsing and plainName and H.Current() == "buy" then
        local plain = plainName
        local want = wanted
        searchBox:SetText(plain)
        H.Search(plain, true)
        wanted = want
        return
    end
    -- What Upgrades sent you for: what it costs now, or that it's gone.
    if wanted and not browsing then
        local low, unnamed
        for _, entry in ipairs(list) do
            if entry.name == "Loading..." then unnamed = true end
            if entry.itemID == wanted.itemID and entry.name == wanted.name and entry.price > 0 and (not low or entry.price < low) then low = entry.price end
        end
        -- Only other endings of it left: this one is gone too.
        if low or #list == 0 or (not unnamed and FullResults()) then
            ns.NoteLive(wanted.key, low or false)
            if not low then wantedSay = #list == 0 and "Gone since prices were read." or "Gone. These are other versions."
            elseif wanted.price and low ~= wanted.price then wantedSay = ("Now %s, was %s."):format(ns.MoneyText(low), ns.MoneyText(wanted.price)) end
            wanted = nil
        end
    end
    local message
    if #list == 0 then
        if browsing then message = "Searching..."
        elseif lastSearch ~= "" then message = ("Nothing called \"%s\" is up for sale."):format(lastSearch)
        else message = "Nothing like that is up for sale." end
        if not browsing and H.FiltersSet() > 0 then message = message .. "\n\nYou have filters on: press Filters to change them." end
    end
    results:SetItems(list, message, keep)
    if H.Current() == "buy" and not item then
        if wantedSay then H.Say(wantedSay, true)
        elseif #list > 0 then H.Say(("%d%s %s of thing found."):format(#list, FullResults() and "" or "+", #list == 1 and FullResults() and "kind" or "kinds")) end
        H.PadRefresh(not keep and not drilling and results.rows[1] and results.rows[1]:IsShown() and results.rows[1] or nil)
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
    drilling = entry.subs and true or false
    if not category and searchBox:GetText() == "" then H.Home(); return end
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
    item.askedAt = GetTime()
    local before = H.sentCount
    pcall(C_AuctionHouse.SendSearchQuery, item.itemKey, item.commodity and {} or ItemSorts(), false)
    -- Ignored (its details aren't loaded yet): ask again soon.
    if H.sentCount == before and C_AuctionHouse.GetItemKeyInfo then
        pcall(C_AuctionHouse.GetItemKeyInfo, item.itemKey)
        item.askedAt = item.askedAt - 2.4
    end
end

-- A quiet look at one row's auctions while the pointer (or the controller)
-- rests on it: the list only knows "Edged Bastard Sword of Shadow
-- Protection" as a group, without its "of" stats; one of its auctions has
-- the full item, and then the tooltip shows it all.
local peek          -- { key, name, again, sent }
local peeked = {}   -- name -> when it was last looked up
function H.PeekSoon(entry, again)
    if not (C_Timer and C_Timer.After and entry and entry.itemKey and entry.name) or entry.commodity then return end
    if peeked[entry.name] and GetTime() - peeked[entry.name] < 30 then return end
    local mine = { key = entry.itemKey, name = entry.name, again = again }
    peek = mine
    C_Timer.After(0.5, function()
        if peek ~= mine or mine.sent then return end
        -- Never in the way: not while a search or an item is open, nor in a fight.
        if item or held or browsing or (InCombatLockdown and InCombatLockdown()) or not GameReady() then return end
        if not (ns.AuctionOpen and ns.AuctionOpen()) then return end
        mine.sent = GetTime()
        peeked[mine.name] = mine.sent
        pcall(C_AuctionHouse.SendSearchQuery, mine.key, ItemSorts(), false)
    end)
end
function H.StopPeek() peek = nil end

-- The look's answer: every auction's full item is remembered, and the
-- tooltip redrawn if it's still up.
function H.PeekAnswer(itemKey)
    local mine = peek
    if not (mine and mine.sent and type(itemKey) == "table" and itemKey.itemID == mine.key.itemID) then return false end
    peek = nil
    local count = tonumber(Call(C_AuctionHouse.GetNumItemSearchResults, itemKey)) or 0
    for i = 1, math.min(count, 20) do
        local info = Call(C_AuctionHouse.GetItemSearchResultInfo, itemKey, i)
        if type(info) == "table" then H.RememberLink(info.itemLink) end
    end
    if mine.again then pcall(mine.again) end
    return true
end

function H.OpenItem(entry)
    peek = nil
    Remember(entry)
    if filterPanel then filterPanel:Hide() end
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
    local was = item
    CancelQuote()
    H.Disarm()
    item = nil
    if not buyPanel then return end
    H.RefreshItem()
    if not quiet then
        H.ShowResults(true)
        -- Back on the line it was opened from.
        for _, row in ipairs(was and results.rows or {}) do
            if row.item and row.item.itemID == was.itemID and row:IsShown()
                and (row.item.itemKey == was.itemKey or (row.item.itemKey and was.itemKey and row.item.itemKey.itemSuffix == was.itemKey.itemSuffix
                    and row.item.itemKey.itemLevel == was.itemKey.itemLevel)) then
                H.PadRefresh(row)
                break
            end
        end
    end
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
                H.RememberLink(info.itemLink)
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
function ns.AgainstUsual(itemID, price, itemKey, link)
    -- "of the Falcon" and the like share one item ID with every other
    -- ending: compared only when a link says which one it is.
    if not ns.VersionKey(itemID, link) and type(itemKey) == "table" and (tonumber(itemKey.itemSuffix) or 0) ~= 0 then return nil end
    -- "Usual" takes several days of prices; one read says nothing.
    local usual, _, days = ns.UsualPrice(itemID, link)
    if not (days and days >= 2) then return nil end
    if not (usual and usual > 0 and price and price > 0) then return nil end
    local percent = math.floor((price / usual - 1) * 100 + 0.5)
    if percent == 0 then return "usual", 0.8, 0.8, 0.8 end
    if percent < 0 then return ("%d%% under"):format(-percent), 0.35, 0.9, 0.35 end
    if percent > 999 then return "way over", 1, 0.45, 0.4 end
    return ("%d%% over"):format(percent), percent > 25 and 1 or 0.9, percent > 25 and 0.45 or 0.75, percent > 25 and 0.4 or 0.4
end

-- A buyout or bid on its way: the game says when it has sent it on, and when
-- it went through. Until then Buy is greyed, so nothing is asked for twice.
local buying

-- What it would change for you, beside the price you're about to pay.
function H.ShowForYou()
    if not forYou then return end
    local words = {}
    if not item.commodity and #listed > 0 then
        local link = (picked or listed[1]).link
        local char = H.TipFor(item.itemID)
        for _, line in ipairs(ns.ForYouLines(item.itemID, link, char) or {}) do
            local right = line.right
            words[#words + 1] = right and ("|cffffd14d%s:|r |cff%02x%02x%02x%s|r"):format(line[1], right[2] * 255, right[3] * 255, right[4] * 255, right[1])
                or line[2] < 1 and ("|cff999999%s|r"):format(line[1]) or line[1]
        end
        local others = {}
        for _, name in ipairs(not char and ns.BetterFor(item.itemID, link) or {}) do if name ~= "you" then others[#others + 1] = name end end
        if #others > 0 then words[#words + 1] = "|cff66ff66Better for: " .. table.concat(others, ", ") .. "|r" end
    end
    forYou:SetText(table.concat(words, "\n"))
end

function H.RefreshBuy()
    if not item then return end
    local money = tonumber(GetMoney and Call(GetMoney)) or 0
    for _, part in ipairs({ amountBox, amountLabel, minus10, minus1, plus1, plus10 }) do part:SetShown(item.commodity and true or false) end
    bidButton:Hide()
    noteText:SetText("")
    H.ShowForYou()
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
    if buying then
        buyButton:SetLabel("Buying...")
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
    for _, part in ipairs({ kinds.frame, results.frame, searchBox, view.search, sortButton, filterButton }) do part:SetShown(not on) end
    for _, part in ipairs({ backButton, title, usualText, itemIcon, listings.frame, buyPanel, view.again }) do part:SetShown(on) end
    if not on then return end
    filterPanel:Hide()
    title:SetText(item.name or "")
    title:SetTextColor(H.QualityColor(item.quality))
    itemIcon:SetTexture(item.icon)
    local usual, source, days, seen = ns.UsualPrice(item.itemID)
    local versions = false
    for _, entry in ipairs(listed) do if ns.VersionKey(item.itemID, entry.link) then versions = true break end end
    usualText:SetText(usual and ((versions and "Cheapest version, " or "") .. ns.PriceWord(source, days, not versions, seen) .. ": " .. ns.MoneyText(usual) .. " each") or "No usual price known yet")
    listings.heads.who:SetText(item.commodity and "Seller" or "Time left")
    -- No heading over a column with nothing in it.
    local compares = false
    for _, entry in ipairs(listed) do
        if ns.AgainstUsual(item.itemID, entry.price, item.itemKey, entry.link) then compares = true break end
    end
    listings.heads.against:SetText(compares and "Against usual" or "")
    listings:SetItems(listed, item.waiting and "Looking it up..." or "None for sale right now.", true)
    H.PadJump(listings.rows[1], "UP", backButton)
    H.PadWide(backButton)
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
    if not (picked and picked.price) or buying then return end
    if H.Arm(buyButton, picked.auctionID, "Sure? Pay " .. ns.MoneyText(picked.price), H.RefreshBuy) then
        buying = { id = picked.auctionID, at = GetTime() }
        if pcall(C_AuctionHouse.PlaceBid, picked.auctionID, picked.price) then
            H.Say("Buying " .. item.name .. "...")
        else
            buying = nil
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
    searchBox.hint:SetFontObject("GameFontDisable")
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus(); H.Search(self:GetText()) end)
    view.search = H.Button(parent, "Search", 90, function() searchBox:ClearFocus(); drilling = false; H.Search(searchBox:GetText()) end, "go")
    H.PadGlyph(view.search, 3)
    view.search:SetPoint("LEFT", searchBox, "RIGHT", 6, 0)
    sortButton = H.Button(parent, SORT_LABEL[sortBy], 130, function()
        for i, key in ipairs(SORTS) do if key == sortBy then sortBy = SORTS[i % #SORTS + 1] break end end
        sortButton:SetLabel(SORT_LABEL[sortBy])
        if sortBy == "have" or sortBy == "level" then H.ShowResults() else H.Search(lastSearch, filtersOff ~= nil) end
    end)
    sortButton:SetPoint("LEFT", view.search, "RIGHT", 6, 0)
    filterButton = H.Button(parent, "Filters", 90, function()
        if filtersOff then filtersOff = nil; H.RefreshFilters() end
        filterPanel:SetShown(not filterPanel:IsShown())
        H.PadRefresh(filterPanel:IsShown() and filterPanel.first or filterButton)
    end)
    filterButton:SetPoint("LEFT", sortButton, "RIGHT", 6, 0)
    H.PadWide(sortButton, filterButton)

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
            { key = "level", title = "Level", width = 50 },
            { key = "have", title = "For sale", width = 70 },
            { key = "price", title = "From, each", width = 150 },
            { key = "against", title = "Against usual", width = 110 },
        },
        fill = function(row, entry)
            row.icon:SetTexture(entry.icon)
            row.name:SetText(entry.name)
            row.name:SetTextColor(H.QualityColor(entry.quality))
            -- Meets a gear goal of your SecondOpinion plan: marked before
            -- the name, the row tinted blue (the only mark on this list).
            local id = entry.itemKey and entry.itemKey.itemID or entry.itemID
            local tag = id and ns.UpgradeTag(id)
            if tag == "plan" then row.name:SetText("|cff66ccffPlan|r  " .. entry.name) end
            if not row.tint then
                row.tint = row:CreateTexture(nil, "BACKGROUND", nil, 1)
                row.tint:SetAllPoints()
                row.tint:SetColorTexture(0.2, 0.5, 0.9, 0.16)
            end
            row.tint:SetShown(tag == "plan")
            local need = H.NeedsLevel(entry.itemKey and entry.itemKey.itemID or entry.itemID)
            row.level:SetText(need or "")
            if need then
                local mine = tonumber(UnitLevel and UnitLevel("player")) or 0
                if need > mine then row.level:SetTextColor(1, 0.3, 0.3) else row.level:SetTextColor(0.85, 0.85, 0.85) end
            end
            if entry.find or entry.seen then
                row.have:SetText(entry.need and tostring(entry.need) or "")
                row.price:SetText(entry.price > 0 and ns.MoneyText(entry.price) or "")
                return
            end
            row.have:SetText(entry.have > 0 and tostring(entry.have) or "")
            row.price:SetText(entry.price > 0 and ns.MoneyText(entry.price) or "bids only")
            local text, r, g, b = ns.AgainstUsual(entry.itemID, entry.price, entry.itemKey)
            row.against:SetText(text or "")
            if text then row.against:SetTextColor(r, g, b) end
        end,
        click = function(entry)
            if entry.find then searchBox:SetText(entry.find); drilling = false; H.Search(entry.find) else H.OpenItem(entry) end
        end,
        tip = function(entry, row)
            if not entry.itemKey then
                if entry.itemID then H.Tip(row, function(tip) tip:SetItemByID(entry.itemID) end) end
                return
            end
            local function Fill(tip)
                local key = entry.itemKey
                -- The game's own group tooltip leaves out the "of Healing"
                -- kind of stats; an auction of it has them all.
                local link = H.KnownLink(entry.name, key.itemID)
                if link then
                    tip:SetHyperlink(link)
                elseif tip.SetItemKey then
                    tip:SetItemKey(key.itemID, key.itemLevel or 0, key.itemSuffix or 0)
                    tip:AddLine("Looking up its full stats...", 0.6, 0.6, 0.6, true)
                else
                    tip:SetItemByID(key.itemID)
                end
            end
            H.Tip(row, Fill)
            if not H.KnownLink(entry.name, entry.itemKey.itemID) then
                H.PeekSoon(entry, function()
                    if ns.PadHints.Telling(row) or (GameTooltip.IsOwned and GameTooltip:IsOwned(row)) then H.Tip(row, Fill) end
                end)
            end
        end,
    })
    results.frame:SetPoint("BOTTOMRIGHT", 0, 0)

    -- The filters, over the results.
    filterPanel = H.Panel(parent)
    filterPanel.padCover = true   -- over the results: the controller stays on it
    filterPanel:SetFrameLevel((tonumber(parent:GetFrameLevel()) or 1) + 30)
    filterPanel:SetPoint("BOTTOMRIGHT", 0, 0)
    filterPanel:EnableMouse(true)
    ns.Fill(filterPanel, 0.07, 0.06, 0.06, 1)
    filterPanel:Hide()
    -- The results go while it's up, so the controller can't wander behind it.
    filterPanel:SetScript("OnShow", function() results.frame:Hide() end)
    filterPanel:SetScript("OnHide", function() if not item then results.frame:Show() end end)
    local ticks = {}
    local names = { [2] = "Only what I can use", [6] = "Poor", [7] = "Common", [8] = "Uncommon", [9] = "Rare", [10] = "Epic", [11] = "Legendary" }
    for _, group in ipairs(FilterGroups()) do
        for _, filter in ipairs(group.filters or {}) do
            local words = type(AUCTION_HOUSE_FILTER_STRINGS) == "table" and AUCTION_HOUSE_FILTER_STRINGS[filter] or names[filter]
            if type(words) == "string" then
                local tick = H.Button(filterPanel, words, 206, function()
                    Filters().on[filter] = not FilterOn(filter)
                    H.RefreshFilters()
                end)
                tick.fixed, tick.filter, tick.words = true, filter, words
                ticks[#ticks + 1] = tick
            end
        end
    end
    filterPanel.first = ticks[1]
    local levelText = H.Text(filterPanel, "GameFontHighlight")
    levelText:SetText("Level from")
    local toText = H.Text(filterPanel, "GameFontHighlight")
    toText:SetText("to")
    local low, high = H.Box(filterPanel, 56, true, 3), H.Box(filterPanel, 56, true, 3)
    local function ReadLevels()
        local set = Filters()
        set.low, set.high = tonumber(low:GetText()) or 0, tonumber(high:GetText()) or 0
        H.RefreshFilters()
    end
    low:SetScript("OnTextChanged", function(_, byHand) if byHand then ReadLevels() end end)
    high:SetScript("OnTextChanged", function(_, byHand) if byHand then ReadLevels() end end)
    low:SetScript("OnTabPressed", function() high:SetFocus() end)
    local mine = H.Button(filterPanel, "Around my level", 150, function()
        local level = tonumber(Call(UnitLevel, "player")) or 1
        local set = Filters()
        set.low, set.high = math.max(1, level - 5), level
        H.RefreshFilters()
    end)
    local clear = H.Button(filterPanel, "Clear filters", 150, function()
        ns.db.houseFilters = nil
        H.RefreshFilters()
    end)
    local done = H.Button(filterPanel, "Search with these", 206, function() drilling = false; H.Search(searchBox:GetText()) end, "go")
    H.PadGlyph(done, 2)
    function filterPanel:Update()
        local set = Filters()
        for _, tick in ipairs(ticks) do
            local on = FilterOn(tick.filter)
            tick:SetLabel((on and "|cff50d050On|r   " or "|cff909090Off|r   ") .. tick.words)
            tick.fill:SetColorTexture(on and 0.30 or 0.10, on and 0.22 or 0.08, on and 0.12 or 0.07, 1)
        end
        for box, value in pairs({ [low] = set.low or 0, [high] = set.high or 0 }) do
            if not box:HasFocus() then box:SetText(value > 0 and tostring(value) or "") end
        end
    end
    H.OnLayout(function(M)
        local gap = M.button + 8
        filterPanel:SetPoint("TOPLEFT", 200, -gap)
        for index, tick in ipairs(ticks) do
            tick:SetPoint("TOPLEFT", 14 + ((index - 1) % 3) * 214, -14 - math.floor((index - 1) / 3) * gap)
        end
        local y = -22 - math.ceil(#ticks / 3) * gap
        low:SetPoint("TOPLEFT", 100, y)
        levelText:SetPoint("RIGHT", low, "LEFT", -10, 0)
        toText:SetPoint("LEFT", low, "RIGHT", 8, 0)
        high:SetPoint("LEFT", toText, "RIGHT", 8, 0)
        mine:SetPoint("LEFT", high, "RIGHT", 12, 0)
        done:SetPoint("BOTTOMLEFT", 14, 14)
        clear:SetPoint("LEFT", done, "RIGHT", 8, 0)
    end)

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
            { key = "count", title = "How many", width = 86 },
            { key = "against", title = "Against usual", width = 100 },
            { key = "who", title = "Seller", width = 150, justify = "RIGHT" },
        },
        fill = function(row, entry)
            row.name:SetText(entry.price and ns.MoneyText(entry.price) or ("bid " .. ns.MoneyText(entry.bid or 0)))
            row.count:SetText(tostring(entry.quantity))
            local text, r, g, b = ns.AgainstUsual(item and item.itemID, entry.price, item and item.itemKey, entry.link)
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
                H.PadRefresh(buyButton)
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
    forYou = H.Text(buyPanel, "GameFontHighlight", "CENTER")
    buyButton = H.Button(buyPanel, "Buy", 270, PressBuy, "go")
    H.PadGlyph(buyButton, 1)
    buyButton.tall, buyButton.fixed = true, true
    bidButton = H.Button(buyPanel, "Bid", 130, PressBid)
    view.again = H.Button(buyPanel, "Look again", 130, function()
        if item then item.waiting = true; CancelQuote(); QueryItem(); H.RefreshItem() end
    end)

    view.add = H.Button(buyPanel, "Add to shopping list", 200, function()
        if not item then return end
        local added, list = ns.AddToList(nil, item.itemID, item.name, item.commodity and quantity or 1)
        H.Say(("%s is on %s (%d wanted)."):format(added.name, list.name, added.want))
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
        forYou:SetPoint("TOPLEFT", buyPanel, "TOPLEFT", 12, y - M.button - 14)
        forYou:SetPoint("TOPRIGHT", buyPanel, "TOPRIGHT", -12, y - M.button - 14)
        view.again:SetPoint("BOTTOM", buyPanel, "BOTTOM", 0, 12)
        view.add:SetPoint("BOTTOM", view.again, "TOP", 0, 8)
    end)
    H.RefreshKinds()
    H.ShowResults()
    H.RefreshItem()
    H.RefreshFilters()
end

-- For a new player (PadHints.lua).
H.AddTips("buy", {
    { id = "buy-find", text = "Choose a kind of thing on the left, or type a name and press {Y}.",
        mouse = "Choose a kind of thing on the left, or type a name and press Search.", at = function() return view.search end, when = function() return not item end },
    { id = "buy-filter", text = "Too much to go through? Filters can show only what you can use, or what is around your level.", at = function() return filterButton end, when = function() return not item end },
    { id = "buy-strip", text = "This strip always says what the cursor is on. {X} opens an item's whole tooltip, and {X} again puts it away.", at = function() return H.Frame().padStrip end, padOnly = true },
})

function view.show()
    H.RefreshKinds()
    if item then item.waiting = true; QueryItem(); H.RefreshItem() else H.ShowResults(true) end
end
function view.leave() CancelQuote(); H.RefreshBuy() end
function view.back()
    if item then H.CloseItem(); return true end
    if filterPanel:IsShown() then filterPanel:Hide(); H.PadRefresh(filterButton); return true end
    if not atHome then H.Home(); H.PadRefresh(kinds.rows[1]); return true end
end
function view.hide()
    CancelQuote()
    item = nil
    if results then H.Home() end
end
function view.target()
    if item then return listings.rows[1] and listings.rows[1]:IsVisible() and listings.rows[1] or backButton end
    local first = not atHome and results and results.rows[1]
    return first and first:IsVisible() and first or (kinds and kinds.rows[1])
end
function view.tick()
    SendHeld()
    if buying and GetTime() - buying.at > (buying.sent and 8 or 2) then
        H.Say(buying.sent and "The auction house didn't answer. Check your mail before buying again."
            or "The game didn't send that. Press Buy again.", true)
        buying = nil
        H.RefreshBuy()
    end
    -- A dropped question gets asked again.
    if browsing and sentQuery and GetTime() - sentAt > 4 and GameReady() then
        resent = resent + 1
        if resent <= 3 then
            held = sentQuery
            SendHeld()
        else
            browsing, sentQuery = false, nil
            results:SetItems({}, "The auction house isn't answering. Search again in a moment.")
        end
    end
    if item and item.waiting and GetTime() - (item.askedAt or 0) > 3 and (item.tries or 0) < 3 and GameReady() then
        item.tries = (item.tries or 0) + 1
        QueryItem()
    end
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
        "ITEM_KEY_ITEM_INFO_RECEIVED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_NEW_RESULTS_RECEIVED", "COMMODITY_PRICE_UPDATED",
        "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED", "AUCTION_HOUSE_PURCHASE_COMPLETED",
        "PLAYER_MONEY", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
        "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT", "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED", "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_CLOSED" }) do
    pcall(events.RegisterEvent, events, event)
end
local function Requested(itemID) return H.Current() == "buy" and item and item.itemID == itemID end
events:SetScript("OnEvent", function(_, event, arg, arg2)
    if event == "AUCTION_HOUSE_THROTTLED_MESSAGE_SENT" or event == "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED" then
        if buying then buying.sent = true end
        return
    elseif event == "AUCTION_HOUSE_CLOSED" then
        buying = nil
        return
    elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
        if buying then buying = nil; H.RefreshBuy() end
        return
    elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
        buying = nil
    end
    if not (ns.db and results and H.Frame() and H.Frame():IsShown()) then return end
    if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then ns.Try("SendHeld", SendHeld); return end
    if atHome and event:find("BROWSE", 1, true) then return end
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
        -- An older search's answer.
        if held then return end
        browsing, sentQuery = false, nil
        local added = event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED"
        ns.Try("ShowResults", H.ShowResults, added, added and arg or nil)
        -- A few more pages, so the list isn't cut short.
        if not FullResults() and #results.items < 500 then pcall(C_AuctionHouse.RequestMoreBrowseResults) end
    elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        if held then return end
        browsing, sentQuery = false, nil
        results:SetItems({}, "The auction house couldn't search just now. Try again in a moment.")
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        if not infoPending and not item and not atHome and C_Timer and C_Timer.After then
            infoPending = true
            C_Timer.After(0.3, function() infoPending = false; if not item and not atHome then ns.Try("ShowResults", H.ShowResults, true) end end)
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
        if not item and H.PeekAnswer(arg) then return end
        if type(arg) == "table" and Requested(arg.itemID) then
            item.commodity, item.waiting = false, false
            local before = picked and picked.auctionID
            ReadListings()
            ns.NoteVersions(item.itemID, listed)
            picked = nil
            for _, entry in ipairs(listed) do if before and entry.auctionID == before then picked = entry end end
            H.RefreshItem()
            H.PadRefresh(listings.rows[1])
        end
    elseif event == "AUCTION_HOUSE_NEW_RESULTS_RECEIVED" then
        -- Maybe all the game answers with none of it for sale; believed only
        -- when it says it has the results.
        local of = item
        if of and of.waiting and type(arg) == "table" and Requested(arg.itemID) and C_Timer and C_Timer.After then
            C_Timer.After(0.7, function()
                if item ~= of or not of.waiting or not Call(C_AuctionHouse.HasSearchResults, arg) then return end
                of.waiting = false
                ns.Try("ReadListings", ReadListings)
                H.RefreshItem()
                H.PadRefresh()
            end)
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
            local gift = H.gift and H.gift.id == item.itemID and H.gift
            if gift then
                -- For another of your characters: remembered until they have it.
                ns.AddGift(gift.char, { id = item.itemID, name = item.name, link = picked and picked.link, icon = item.icon, quality = item.quality, slot = gift.slot })
                H.gift = nil
                H.Say(("Bought for %s. Collect it from your mail, then %s."):format(gift.char.name, type(MailMateDB) == "table" and "Quick send it" or "mail it to them"))
            else
                H.Say(("Bought %s. It's in the mail."):format(item.name))
            end
            picked = nil
            QueryItem()
            H.RefreshBuy()
        end
    elseif event == "PLAYER_MONEY" then
        H.RefreshBuy()
    end
end)
