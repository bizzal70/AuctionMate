local addonName, ns = ...

-- Shopping lists: named lists of things to buy, each with how many you
-- want. The panel shows how many are still needed (what's in your bags
-- counts), what they usually cost, and at the auction house a Search
-- button runs the game's own search for one, so you buy in the game's Buy
-- tab as usual. AuctionMate never buys anything itself.
--
-- Saved account-wide: AuctionMateDB.lists = { { name =, items = { { id =
-- (item ID or nil), name =, want = } } } } and AuctionMateDB.listIndex.

local WIDTH, ROW_HEIGHT, ROWS = 400, 20, 9
local ARM_TIME = 4

local panel, rows, nameLabel, addBox, totalLabel, deleteButton, searchNext, newBox
local emptyText, prevButton, nextButton, columns
local NO_LISTS = "|cffffd100No shopping lists yet.|r\n\n"
    .. "1. Type an item's name in the top box below (or shift-click an item) and press Add. "
    .. "A list called Shopping is made for it.\n\n"
    .. "2. For more lists, name one in the bottom box and press New list.\n\n"
    .. "3. At the auction house, Search next looks up each thing you still need; "
    .. "you buy in the game's own window.\n\n"
    .. "|cff999999The crafting panel can also put a recipe's reagents on a list.|r"
local EMPTY_LIST = "|cffffd100This list is empty.|r\n\n"
    .. "Type an item's name in the box below (or shift-click an item from your bags) and press Add. "
    .. "Add it again to want more."

local offset = 0
local deleteArmedAt
local nextIndex = 0

local function Usable(value) return ns.Usable(value) end

----------------------------------------------------------------------------
-- The lists
----------------------------------------------------------------------------

local function Lists()
    ns.db.lists = type(ns.db.lists) == "table" and ns.db.lists or {}
    return ns.db.lists
end

function ns.CurrentList()
    local lists = Lists()
    if #lists == 0 then return nil end
    local index = math.max(1, math.min(tonumber(ns.db.listIndex) or 1, #lists))
    ns.db.listIndex = index
    return lists[index], index
end

function ns.FindList(name)
    for index, list in ipairs(Lists()) do
        if list.name:lower() == name:lower() then return list, index end
    end
end

function ns.NewList(name)
    name = (name or ""):match("^%s*(.-)%s*$")
    if name == "" then name = "List " .. (#Lists() + 1) end
    local list = ns.FindList(name)
    if not list then
        list = { name = name, items = {} }
        table.insert(Lists(), list)
    end
    local _, index = ns.FindList(name)
    ns.db.listIndex = index
    return list
end

-- For other addons (AltGlance's craft plan card): items = { { id, name, n } }
-- onto the list of that name (made if need be). Says what went on it.
function AuctionMate_AddShopping(items, listName)
    local ok = pcall(function()
        if not (ns.db and type(items) == "table" and #items > 0) then return end
        local list = ns.FindList(listName or "Shopping") or ns.NewList(listName or "Shopping")
        local names = {}
        for _, item in ipairs(items) do
            ns.AddToList(list, item.id, item.name, item.n)
            names[#names + 1] = ("%s x%d"):format(item.name, item.n)
        end
        ns.Print(("Added %s to %s. It opens with the auction house, or /auctionmate lists."):format(table.concat(names, ", "), list.name))
        if ns.RefreshShopping then ns.RefreshShopping() end
    end)
    return ok
end

-- The item ID and name in a link ("|Hitem:2589:...|h[Linen Cloth]|h"),
-- or a plain name.
function ns.ParseItem(text)
    if type(text) ~= "string" then return nil end
    local id = tonumber(text:match("item:(%d+)"))
    local name = text:match("%[(.-)%]") or text:match("^%s*(.-)%s*$")
    if id and (not name or name == "") and C_Item and C_Item.GetItemNameByID then
        local ok, found = pcall(C_Item.GetItemNameByID, id)
        if ok and Usable(found) then name = found end
    end
    if not name or name == "" then return nil end
    return id, name
end

-- Adds `want` of an item to a list (the current one, or a new "Shopping"
-- list when there is none); the same item adds up.
function ns.AddToList(list, id, name, want)
    list = list or ns.CurrentList() or ns.NewList("Shopping")
    want = math.max(1, math.floor(tonumber(want) or 1))
    for _, item in ipairs(list.items) do
        if (id and item.id == id) or (not id and not item.id and item.name:lower() == name:lower()) then
            item.want = item.want + want
            item.name = name or item.name
            return item, list
        end
    end
    local item = { id = id, name = name, want = want }
    list.items[#list.items + 1] = item
    return item, list
end

function ns.RemoveFromList(list, index)
    if list and list.items[index] then table.remove(list.items, index) end
end

-- The item ID for a name typed into a list: from the game's item cache,
-- else from your bags. Remembered on the item once found.
function ns.ResolveItem(item)
    if type(item) ~= "table" then return nil end
    if item.id then return item.id end
    local name = type(item.name) == "string" and item.name or nil
    if not name or name == "" then return nil end
    local id
    if C_Item and C_Item.GetItemInfoInstant then
        local ok, found = pcall(C_Item.GetItemInfoInstant, name)
        if ok and type(found) == "number" then id = found end
    end
    if not id and C_Item and C_Item.GetItemInfo then
        local ok, _, link = pcall(C_Item.GetItemInfo, name)
        if ok and type(link) == "string" then id = tonumber(link:match("item:(%d+)")) end
    end
    if not id and C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo then
        local wanted = name:lower()
        for bag = 0, 5 do
            local okSlots, slots = pcall(C_Container.GetContainerNumSlots, bag)
            for slot = 1, (okSlots and tonumber(slots) or 0) do
                local okInfo, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
                local link = okInfo and type(info) == "table" and info.hyperlink
                local inBag = type(link) == "string" and link:match("%[(.-)%]")
                if inBag and inBag:lower() == wanted then id = info.itemID or tonumber(link:match("item:(%d+)")) end
                if id then break end
            end
            if id then break end
        end
    end
    if id then item.id = id end
    return id
end

-- How many of an item are in your bags.
-- How many this character has, in the bags and the bank (the game knows
-- the bank's from the last visit). HaveInBank: how many of them are in the bank.
function ns.HaveCount(item)
    ns.ResolveItem(item)
    if not (item.id and C_Item and C_Item.GetItemCount) then return 0 end
    local ok, bags = pcall(C_Item.GetItemCount, item.id)
    bags = ok and Usable(bags) and tonumber(bags) or 0
    local okAll, all = pcall(C_Item.GetItemCount, item.id, true)
    all = math.max(bags, okAll and Usable(all) and tonumber(all) or 0)
    return all
end
function ns.HaveInBank(item)
    local all = ns.HaveCount(item)
    if all == 0 then return 0 end
    local ok, bags = pcall(C_Item.GetItemCount, item.id)
    return math.max(0, all - (ok and Usable(bags) and tonumber(bags) or 0))
end

-- How many are still needed, and their cost at the usual price (nil when
-- there's no price).
function ns.StillNeeded(item)
    local need = math.max(0, item.want - ns.HaveCount(item))
    local each, source, days, seen = nil, nil, nil, nil
    if item.id then each, source, days, seen = ns.UsualPrice(item.id) end
    return need, each and each * need or nil, each, source, days, seen
end

----------------------------------------------------------------------------
-- Searching at the auction house
----------------------------------------------------------------------------

function ns.AuctionOpen()
    if ns.auctionOpen then return true end
    return AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown() and true or false
end

-- With the controller UI on: only the question goes to the auction house,
-- and the game's window shows the answer by itself. Switching its tab or
-- typing in its search box from here makes it rebuild its buttons on an
-- addon's behalf, and the controller's buttons can stop working until a
-- /reload (seen with another addon that did the same).
local function AskOnly(item)
    local api = C_AuctionHouse
    if api and api.IsThrottledMessageSystemReady then
        local ok, ready = pcall(api.IsThrottledMessageSystemReady)
        if ok and ready == false then
            ns.Print("The auction house is still busy. Press it again in a moment.")
            return false
        end
    end
    local sorts = {}
    if Enum and Enum.AuctionHouseSortOrder then sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } end
    if not (api and api.SendBrowseQuery
            and pcall(api.SendBrowseQuery, { searchString = item.name, sorts = sorts, filters = {}, itemClassFilters = {} })) then
        ns.Print("The auction house didn't take that search. Press it again in a moment.")
        return false
    end
    local results = AuctionHouseFrame and AuctionHouseFrame.BrowseResultsFrame
    if results and results.IsVisible and not results:IsVisible() then
        ns.Print(("Searched for %s: open the game's Buy tab to see it."):format(item.name))
    end
    return true
end

-- Runs the game's own search for an item's name, on its Buy tab.
function ns.SearchFor(item)
    if not ns.AuctionOpen() then
        ns.Print("Open the auction house to search for " .. item.name .. ".")
        return false
    end
    if ns.H and ns.H.Current() then return ns.H.SearchFor(item.name, item.id) end
    if ns.H and ns.H.PadUI and ns.H.PadUI() then return AskOnly(item) end
    local house = AuctionHouseFrame
    if house and house.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy then
        pcall(house.SetDisplayMode, house, AuctionHouseFrameDisplayMode.Buy)
    end
    local bar = house and house.SearchBar
    if bar and bar.SearchBox and bar.SearchBox.SetText then
        bar.SearchBox:SetText(item.name)
        if bar.StartSearch and pcall(bar.StartSearch, bar) then return true end
        if bar.SearchButton and bar.SearchButton.Click and pcall(bar.SearchButton.Click, bar.SearchButton) then return true end
    end
    if C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
        local sorts = {}
        if Enum and Enum.AuctionHouseSortOrder then sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } } end
        if pcall(C_AuctionHouse.SendBrowseQuery, { searchString = item.name, sorts = sorts, filters = {}, itemClassFilters = {} }) then
            return true
        end
    end
    ns.Print("The auction house's search didn't answer; type " .. item.name .. " into its search box.")
    return false
end

-- Searches for the next item still needed on the current list, going round.
function ns.SearchNext()
    local list = ns.CurrentList()
    if not list or #list.items == 0 then
        ns.Print("This list is empty.")
        return nil
    end
    for step = 1, #list.items do
        local index = (nextIndex + step - 1) % #list.items + 1
        local item = list.items[index]
        if ns.StillNeeded(item) > 0 then
            -- Not taken (the auction house is busy): the next press asks
            -- for this one again.
            local before = nextIndex
            nextIndex = index
            if not ns.SearchFor(item) then nextIndex = before end
            return item
        end
    end
    ns.Print("You have everything on " .. list.name .. ".")
    return nil
end

----------------------------------------------------------------------------
-- The panel
----------------------------------------------------------------------------

local Button = function(...) return ns.Button(...) end

local function ResetDelete()
    deleteArmedAt = nil
    if deleteButton then deleteButton.label:SetText("Delete list"); deleteButton:SetWidth(76) end
end

function ns.RefreshShopping()
    if not (panel and panel:IsShown()) then return end
    local list, index = ns.CurrentList()
    local count = #Lists()
    nameLabel:SetText(list and (count > 1 and ("%s  |cff999999(%d of %d)|r"):format(list.name, index, count) or list.name)
        or "Shopping lists")
    prevButton:SetShown(count > 1)
    nextButton:SetShown(count > 1)
    prevButton:SetAlpha((index or 1) > 1 and 1 or 0.4)
    nextButton:SetAlpha((index or 1) < count and 1 or 0.4)
    nameLabel:ClearAllPoints()
    nameLabel:SetPoint("LEFT", count > 1 and nextButton or prevButton, count > 1 and "RIGHT" or "LEFT", count > 1 and 8 or 2, 0)
    nameLabel:SetPoint("RIGHT", deleteButton, "LEFT", -8, 0)
    deleteButton:SetShown(list ~= nil)
    local items = list and list.items or {}
    columns:SetShown(#items > 0)
    if not list then emptyText:SetText(NO_LISTS) elseif #items == 0 then emptyText:SetText(EMPTY_LIST) end
    emptyText:SetShown(#items == 0)
    offset = math.max(0, math.min(offset, #items - ROWS))
    local total, unpriced, needed = 0, 0, 0
    for _, item in ipairs(items) do
        local need, cost = ns.StillNeeded(item)
        if need > 0 then
            needed = needed + 1
            if cost then total = total + cost else unpriced = unpriced + 1 end
        end
    end
    for i = 1, ROWS do
        local row, item = rows[i], items[i + offset]
        row.index = i + offset
        if item then
            local need, cost = ns.StillNeeded(item)
            row.name:SetText(item.name)
            if need == 0 then row.name:SetTextColor(0.5, 0.8, 0.5) else row.name:SetTextColor(1, 1, 1) end
            row.count:SetText(("%d/%d"):format(math.min(item.want, ns.HaveCount(item)), item.want))
            row.cost:SetText(need == 0 and "|cff50d050got it|r" or (cost and ns.MoneyText(cost) or "|cff808080no price|r"))
            row:Show()
        else
            row:Hide()
        end
    end
    if #items == 0 then
        totalLabel:SetText("")
    elseif needed == 0 then
        totalLabel:SetText("|cff50d050You have everything on this list.|r")
    else
        totalLabel:SetText(("Still to buy: %d %s, about %s%s"):format(needed, needed == 1 and "item" or "items",
            ns.MoneyText(total), unpriced > 0 and (" (%d without a price)"):format(unpriced) or ""))
    end
    searchNext:SetAlpha((ns.AuctionOpen() and needed > 0) and 1 or 0.4)
end

local function CreatePanel()
    local height = ns.DOCK_HEIGHT
    panel = CreateFrame("Frame", "AuctionMateShopping", UIParent)
    panel:SetSize(WIDTH, height)
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:Hide()
    panel.header = ns.StyleWindow(panel, function() ns.CloseAuctionWindow() end, ns.SaveDock)
    ns.AddTabs(panel.header, "lists")
    panel:SetScript("OnMouseWheel", function(_, delta) offset = math.max(0, offset - delta); ns.RefreshShopping() end)
    tinsert(UISpecialFrames, "AuctionMateShopping")

    -- Which list: arrows step through them (shown when there's more than one).
    prevButton = Button(panel, "<", 20, function()
        ns.db.listIndex = math.max(1, (ns.db.listIndex or 1) - 1); offset = 0; nextIndex = 0; ResetDelete(); ns.RefreshShopping()
    end)
    prevButton:SetPoint("TOPLEFT", 10, -36)
    nextButton = Button(panel, ">", 20, function()
        ns.db.listIndex = math.min(#Lists(), (ns.db.listIndex or 1) + 1); offset = 0; nextIndex = 0; ResetDelete(); ns.RefreshShopping()
    end)
    nextButton:SetPoint("LEFT", prevButton, "RIGHT", 4, 0)
    deleteButton = Button(panel, "Delete list", 76, function() ns.PressDeleteList() end)
    deleteButton:SetPoint("TOPRIGHT", -10, -36)
    nameLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    nameLabel:SetPoint("LEFT", nextButton, "RIGHT", 8, 0)
    nameLabel:SetPoint("RIGHT", deleteButton, "LEFT", -8, 0)
    nameLabel:SetJustifyH("LEFT")
    nameLabel:SetWordWrap(false)

    -- Column headings, lined up with the rows.
    columns = CreateFrame("Frame", nil, panel)
    columns:SetPoint("TOPLEFT", 10, -60)
    columns:SetSize(WIDTH - 20, 14)
    local function Heading(text, point, x)
        local heading = columns:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        heading:SetPoint(point, x, 0)
        heading:SetText(text)
    end
    Heading("Item", "LEFT", 2)
    Heading("Have", "RIGHT", -112)
    Heading("Still costs", "RIGHT", -48)

    -- What to do when there's nothing to show yet.
    emptyText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    emptyText:SetPoint("TOPLEFT", 14, -66)
    emptyText:SetWidth(WIDTH - 28)
    emptyText:SetJustifyH("LEFT")
    emptyText:SetWordWrap(true)

    rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, panel)
        row:SetSize(WIDTH - 20, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 10, -76 - (i - 1) * ROW_HEIGHT)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.07)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 2, 0)
        row.name:SetPoint("RIGHT", -150, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.count = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        row.count:SetPoint("RIGHT", -112, 0)
        row.cost = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.cost:SetPoint("RIGHT", -48, 0)
        row.search = Button(row, "Search", 40, function()
            local list = ns.CurrentList()
            local item = list and list.items[row.index]
            if item then nextIndex = row.index; ns.SearchFor(item) end
        end)
        row.search:SetPoint("RIGHT", -18, 0)
        row.remove = Button(row, "x", 16, function()
            ns.RemoveFromList(ns.CurrentList(), row.index)
            ns.RefreshShopping()
        end)
        row.remove:SetPoint("RIGHT", 0, 0)
        row:SetScript("OnClick", function() row.search:Click() end)
        row:SetScript("OnEnter", function(self) ns.ShowItemTip(self) end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = row
    end

    totalLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    totalLabel:SetPoint("TOPLEFT", 10, -80 - ROWS * ROW_HEIGHT)
    totalLabel:SetWidth(WIDTH - 20)
    totalLabel:SetJustifyH("LEFT")
    totalLabel:SetWordWrap(true)

    -- Adding: a name or a shift-clicked link, then Enter or Add.
    addBox = CreateFrame("EditBox", "AuctionMateShoppingAdd", panel, "InputBoxTemplate")
    addBox:SetSize(WIDTH - 80, 20)
    addBox:SetPoint("BOTTOMLEFT", 16, 36)
    addBox:SetAutoFocus(false)
    ns.Hint(addBox, "Item name, or shift-click an item")
    local function Add()
        local id, name = ns.ParseItem(addBox:GetText())
        if name then
            local item, list = ns.AddToList(nil, id, name, 1)
            ns.Print(("%s is on %s (%d wanted)."):format(item.name, list.name, item.want))
            addBox:SetText("")
        end
        addBox:ClearFocus()
        ns.RefreshShopping()
    end
    addBox:SetScript("OnEnterPressed", Add)
    addBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local add = Button(panel, "Add", 46, Add)
    add:SetPoint("LEFT", addBox, "RIGHT", 6, 0)

    -- A new list: its name, then Enter or New list.
    newBox = CreateFrame("EditBox", "AuctionMateShoppingNew", panel, "InputBoxTemplate")
    newBox:SetSize(WIDTH - 190, 20)
    newBox:SetPoint("BOTTOMLEFT", 16, 10)
    newBox:SetAutoFocus(false)
    ns.Hint(newBox, "New list's name")
    local function New()
        local list = ns.NewList(newBox:GetText())
        newBox:SetText("")
        newBox:ClearFocus()
        offset, nextIndex = 0, 0
        ResetDelete()
        ns.Print("Made the list " .. list.name .. ".")
        ns.RefreshShopping()
    end
    newBox:SetScript("OnEnterPressed", New)
    newBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local new = Button(panel, "New list", 64, New)
    new:SetPoint("LEFT", newBox, "RIGHT", 6, 0)
    searchNext = Button(panel, "Search next", 74, function() ns.SearchNext() end)
    searchNext:SetPoint("BOTTOMRIGHT", -10, 10)
    -- The boxes take what the buttons leave, so nothing runs off the edge.
    addBox:SetWidth(WIDTH - 16 - 6 - add:GetWidth() - 12)
    newBox:SetWidth(math.max(100, WIDTH - 16 - 6 - new:GetWidth() - 10 - searchNext:GetWidth() - 10))

    panel:SetScript("OnShow", function(self) ns.PlaceDocked(self); ns.RefreshShopping() end)
    ns.Fit(panel, WIDTH, height)
end

-- Grey words in an empty box saying what goes there.
function ns.Hint(box, text)
    local hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("LEFT", 2, 0)
    hint:SetText(text)
    local function Update() hint:SetShown(not box:HasFocus() and (box:GetText() or "") == "") end
    box:HookScript("OnTextChanged", Update)
    box:HookScript("OnEditFocusGained", Update)
    box:HookScript("OnEditFocusLost", Update)
    Update()
    box.hint = hint
    return hint
end

-- A list row's tooltip: what you have, the usual price, and what a click does.
function ns.ShowItemTip(row)
    local list = ns.CurrentList()
    local item = list and list.items[row.index]
    if not item then return end
    local need, cost, each, source, days, seen = ns.StillNeeded(item)
    if not ns.PadHints.Own(row, "ANCHOR_RIGHT") then return end
    GameTooltip:SetText(item.name, 1, 1, 1)
    GameTooltip:AddLine(("Have %d of %d wanted"):format(math.min(item.want, ns.HaveCount(item)), item.want), 0.85, 0.85, 0.85)
    local banked = ns.HaveInBank(item)
    if banked > 0 then GameTooltip:AddLine(("%d of them in your bank"):format(banked), 0.85, 0.85, 0.85) end
    if each then
        GameTooltip:AddLine(ns.PriceWord(source, days, true, seen) .. ": " .. ns.MoneyText(each) .. " each" .. (need > 0 and cost and (", " .. ns.MoneyText(cost) .. " for the rest") or ""), 0.85, 0.85, 0.85, true)
    elseif not item.id then
        GameTooltip:AddLine("AuctionMate doesn't know this item yet: shift-click it from your bags or the auction house to add it with its price.", 0.6, 0.6, 0.6, true)
    else
        GameTooltip:AddLine("No price yet: search for it once and AuctionMate remembers.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine(ns.AuctionOpen() and "Click to search the auction house for it." or "At the auction house, click to search for it.", 0.4, 0.9, 0.4, true)
    GameTooltip:AddLine("x takes it off the list.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- Never bigger than the screen.
function ns.Fit(frame, width, height)
    local ok, w, h = pcall(function() return UIParent:GetWidth(), UIParent:GetHeight() end)
    if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
        pcall(frame.SetScale, frame, math.min(1, w * 0.95 / width, h * 0.92 / height))
    end
end

-- Delete list: the first press asks, the second deletes.
function ns.PressDeleteList()
    local list, index = ns.CurrentList()
    if not list then return false end
    if deleteArmedAt and time() - deleteArmedAt <= ARM_TIME then
        table.remove(Lists(), index)
        ns.db.listIndex = math.max(1, index - 1)
        ResetDelete()
        ns.Print("Deleted the list " .. list.name .. ".")
        ns.RefreshShopping()
        return true
    end
    deleteArmedAt = time()
    deleteButton.label:SetText("Press again to delete")
    deleteButton:SetWidth(130)
    local armed = deleteArmedAt
    if C_Timer and C_Timer.After then
        C_Timer.After(ARM_TIME + 0.1, function() if deleteArmedAt == armed then ResetDelete() end end)
    end
    return false
end

function ns.ShoppingPanel(create)
    if create and not panel then CreatePanel() end
    return panel
end

function ns.ShowShopping(show)
    if show == nil then show = not (panel and panel:IsShown()) end
    if show then ns.ShowAuctionTab("lists") else ns.CloseAuctionWindow() end
end

-- Shift-clicking an item while the add box has the cursor puts its link
-- there, as it does in chat.
if hooksecurefunc and ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
        if addBox and addBox.HasFocus and addBox:HasFocus() and type(link) == "string" then
            addBox:SetText(link)
        end
    end)
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "BAG_UPDATE_DELAYED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_SHOW" then
        ns.auctionOpen = true
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ns.auctionOpen = false
    else
        ns.RefreshShopping()
    end
end)
