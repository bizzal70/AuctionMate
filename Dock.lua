local addonName, ns = ...

-- The AuctionMate window beside the auction house: one place, two tabs
-- (Shopping lists, Your auctions). It opens with the auction house on the
-- tab used last, unless you closed it with its x (then the Options button
-- or /auctionmate lists or check opens it again). It sits to the right of
-- the game's window (to its left when there's no room) and remembers where
-- you drag it.

ns.DOCK_HEIGHT = 350

local TABS = { { key = "lists", label = "Shopping lists" }, { key = "mine", label = "Your auctions" } }

local function Panel(key, create)
    if key == "mine" then return ns.MinePanel(create) end
    return ns.ShoppingPanel(create)
end

function ns.SaveDock(frame)
    local point, _, relativePoint, x, y = frame:GetPoint()
    if point then ns.db.dockPoint = { point, relativePoint, x, y } end
end

function ns.PlaceDocked(frame)
    frame:ClearAllPoints()
    local saved, house = ns.db.dockPoint, AuctionHouseFrame
    if type(saved) == "table" and saved[1] then
        frame:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    elseif house and house.IsShown and house:IsShown() then
        local right, screen = house.GetRight and house:GetRight(), UIParent.GetRight and UIParent:GetRight()
        local width = frame:GetWidth() or 330
        if type(right) == "number" and type(screen) == "number" and right + 4 + width > screen then
            frame:SetPoint("TOPRIGHT", house, "TOPLEFT", -4, 0)
        else
            frame:SetPoint("TOPLEFT", house, "TOPRIGHT", 4, 0)
        end
    else
        frame:SetPoint("CENTER")
    end
end

-- The two tabs in a window's header; `current` is the one this window shows.
function ns.AddTabs(header, current)
    header.title:SetText("")
    header.status = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    header.status:SetPoint("RIGHT", header.close, "LEFT", -6, 0)
    header.status:SetJustifyH("RIGHT")
    header.status:SetText(ns.ScanStatus and ns.ScanStatus() or "")
    local x = 6
    for _, tab in ipairs(TABS) do
        local button = CreateFrame("Button", nil, header)
        button:SetSize(94, ns.HEADER - 8)
        button:SetPoint("LEFT", x, 0)
        local on = tab.key == current
        ns.Fill(button, on and 0.30 or 0.10, on and 0.22 or 0.08, on and 0.12 or 0.06, 1)
        ns.Outline(button, on and 0.7 or 0.35)
        button.label = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        button.label:SetPoint("CENTER")
        button.label:SetText(tab.label)
        if not on then button.label:SetTextColor(0.75, 0.75, 0.75) end
        button:SetScript("OnClick", function() ns.ShowAuctionTab(tab.key) end)
        header[tab.key .. "Tab"] = button
        x = x + 98
    end
end

-- Keeps the status in the headers current while the window is open.
local function RefreshStatus()
    local text = ns.ScanStatus and ns.ScanStatus() or nil
    for _, key in ipairs({ "lists", "mine" }) do
        local panel = key == "mine" and ns.MinePanel() or ns.ShoppingPanel()
        if panel and panel:IsShown() and panel.header and panel.header.status then
            panel.header.status:SetText(text or "")
        end
    end
    return text
end
ns.RefreshScanStatus = RefreshStatus
do
    local ticker = CreateFrame("Frame")
    local elapsedTotal = 0
    ticker:SetScript("OnUpdate", function(_, elapsed)
        elapsedTotal = elapsedTotal + elapsed
        if elapsedTotal < 0.5 then return end
        elapsedTotal = 0
        pcall(RefreshStatus)
    end)
end

-- Shows one tab (and hides the other) in the same place.
function ns.ShowAuctionTab(key)
    if key ~= "mine" then key = "lists" end
    ns.db.amTab, ns.db.amShown = key, true
    for _, tab in ipairs(TABS) do
        local panel = Panel(tab.key, tab.key == key)
        if panel then
            if tab.key == key then panel:Show() else panel:Hide() end
        end
    end
    if key == "mine" then pcall(ns.RefreshMine) else pcall(ns.RefreshShopping) end
end

-- Closed with its x: stays closed at the auction house until opened again.
function ns.CloseAuctionWindow(remember)
    for _, tab in ipairs(TABS) do
        local panel = Panel(tab.key)
        if panel then panel:Hide() end
    end
    if remember ~= false then ns.db.amShown = false end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do
    pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
    if not ns.db then return end
    if event == "AUCTION_HOUSE_SHOW" then
        if ns.Active() and ns.db.amShown ~= false then ns.ShowAuctionTab(ns.db.amTab or "lists") end
    else
        ns.CloseAuctionWindow(false)
    end
end)
