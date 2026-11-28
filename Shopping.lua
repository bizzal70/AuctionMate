local addonName, ns = ...

-- Shopping lists: named lists of things to buy, each with how many you
-- want. The panel shows how many are still needed (what's in your bags
-- counts), what they usually cost, and at the auction house a Search
-- button runs the game's own search for one, so you buy in the game's Buy
-- tab as usual. AuctionMate never buys anything itself.
--
-- Saved account-wide: AuctionMateDB.lists = { { name =, items = { { id =
-- (item ID or nil), name =, want = } } } } and AuctionMateDB.listIndex.

local WIDTH, ROW_HEIGHT, ROWS = 300, 20, 10
local ARM_TIME = 4

local panel, rows, nameLabel, addBox, totalLabel, deleteButton, searchNext, newBox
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

-- How many of an item are in your bags.
function ns.HaveCount(item)
    if not (item.id and C_Item and C_Item.GetItemCount) then return 0 end
    local ok, count = pcall(C_Item.GetItemCount, item.id)
    return ok and Usable(count) and tonumber(count) or 0
end

-- How many are still needed, and their cost at the usual price (nil when
-- there's no price).
function ns.StillNeeded(item)
    local need = math.max(0, item.want - ns.HaveCount(item))
    local each = item.id and ns.UsualPrice(item.id)
    return need, each and each * need or nil, each
end

----------------------------------------------------------------------------
-- Searching at the auction house
----------------------------------------------------------------------------

function ns.AuctionOpen()
    if ns.auctionOpen then return true end
    return AuctionHouseFrame and AuctionHouseFrame.IsShown and AuctionHouseFrame:IsShown() and true or false
end

-- Runs the game's own search for an item's name, on its Buy tab.
function ns.SearchFor(item)
    if not ns.AuctionOpen() then
        ns.Print("Open the auction house to search for " .. item.name .. ".")
        return false
    end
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
            nextIndex = index
            ns.SearchFor(item)
            return item
        end
    end
    ns.Print("You have everything on " .. list.name .. ".")
    return nil
end

----------------------------------------------------------------------------
-- The panel
----------------------------------------------------------------------------

local function Fill(frame, r, g, b, a)
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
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

local function ResetDelete()
    deleteArmedAt = nil
    if deleteButton then deleteButton.label:SetText("Delete list"); deleteButton:SetWidth(76) end
end

function ns.RefreshShopping()
    if not (panel and panel:IsShown()) then return end
    local list = ns.CurrentList()
    nameLabel:SetText(list and list.name or "No lists yet")
    local items = list and list.items or {}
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
    if not list then
        totalLabel:SetText("Make a list, or add a recipe's reagents from the crafting panel.")
    elseif #items == 0 then
        totalLabel:SetText("Empty. Type a name below, or shift-click an item into the box.")
    elseif needed == 0 then
        totalLabel:SetText("|cff50d050You have everything on this list.|r")
    else
        totalLabel:SetText(("Still to buy: %d %s, about %s%s"):format(needed, needed == 1 and "item" or "items",
            ns.MoneyText(total), unpriced > 0 and (" (%d without a price)"):format(unpriced) or ""))
    end
    searchNext:SetAlpha(ns.AuctionOpen() and 1 or 0.4)
end

local function Place()
    panel:ClearAllPoints()
    local saved = ns.db.shoppingPoint
    local house = AuctionHouseFrame
    if type(saved) == "table" and saved[1] then
        panel:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    elseif house and house.IsShown and house:IsShown() then
        local right, screen = house.GetRight and house:GetRight(), UIParent.GetRight and UIParent:GetRight()
        if type(right) == "number" and type(screen) == "number" and right + 4 + WIDTH > screen then
            panel:SetPoint("TOPRIGHT", house, "TOPLEFT", -4, 0)
        else
            panel:SetPoint("TOPLEFT", house, "TOPRIGHT", 4, 0)
        end
    else
        panel:SetPoint("CENTER")
    end
end

local function CreatePanel()
    local height = 64 + ROWS * ROW_HEIGHT + 86
    panel = CreateFrame("Frame", "AuctionMateShopping", UIParent)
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
        if point then ns.db.shoppingPoint = { point, relativePoint, x, y } end
    end)
    panel:SetScript("OnMouseWheel", function(_, delta) offset = math.max(0, offset - delta); ns.RefreshShopping() end)
    tinsert(UISpecialFrames, "AuctionMateShopping")

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("Shopping lists")
    local close = Button(panel, "x", 20, function() ns.ShowShopping(false) end)
    close:SetPoint("TOPRIGHT", -6, -6)

    -- Which list: arrows step through them.
    local prev = Button(panel, "<", 20, function()
        ns.db.listIndex = math.max(1, (ns.db.listIndex or 1) - 1); offset = 0; nextIndex = 0; ResetDelete(); ns.RefreshShopping()
    end)
    prev:SetPoint("TOPLEFT", 10, -30)
    local nextList = Button(panel, ">", 20, function()
        ns.db.listIndex = math.min(#Lists(), (ns.db.listIndex or 1) + 1); offset = 0; nextIndex = 0; ResetDelete(); ns.RefreshShopping()
    end)
    nextList:SetPoint("LEFT", prev, "RIGHT", 4, 0)
    nameLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    nameLabel:SetPoint("LEFT", nextList, "RIGHT", 8, 0)
    nameLabel:SetPoint("RIGHT", panel, "RIGHT", -92, 0)
    nameLabel:SetJustifyH("LEFT")
    nameLabel:SetWordWrap(false)
    deleteButton = Button(panel, "Delete list", 76, function() ns.PressDeleteList() end)
    deleteButton:SetPoint("TOPRIGHT", -10, -30)

    rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, panel)
        row:SetSize(WIDTH - 20, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 10, -56 - (i - 1) * ROW_HEIGHT)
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
        rows[i] = row
    end

    totalLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    totalLabel:SetPoint("TOPLEFT", 10, -60 - ROWS * ROW_HEIGHT)
    totalLabel:SetWidth(WIDTH - 20)
    totalLabel:SetJustifyH("LEFT")
    totalLabel:SetWordWrap(true)

    -- Adding: a name or a shift-clicked link, then Enter or Add.
    addBox = CreateFrame("EditBox", "AuctionMateShoppingAdd", panel, "InputBoxTemplate")
    addBox:SetSize(WIDTH - 80, 20)
    addBox:SetPoint("BOTTOMLEFT", 16, 36)
    addBox:SetAutoFocus(false)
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

    panel:SetScript("OnShow", function() Place(); ns.RefreshShopping() end)
    ns.Fit(panel, WIDTH, height)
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

function ns.ShowShopping(show)
    if not panel then CreatePanel() end
    if show == nil then show = not panel:IsShown() end
    if show then panel:Show() else panel:Hide() end
    ns.db.shoppingShown = show
end

function ns.ShoppingPanel() return panel end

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
        if ns.Active() and ns.db.shoppingShown ~= false then
            ns.ShowShopping(true)
            ns.db.shoppingShown = true
        end
    elseif event == "AUCTION_HOUSE_CLOSED" then
        ns.auctionOpen = false
        if panel and panel:IsShown() then panel:Hide() end
    else
        ns.RefreshShopping()
    end
end)
