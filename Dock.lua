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
    -- How the prices are: hover for the whole story, click to read now.
    header.status = header:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    header.status:SetPoint("RIGHT", header.close, "LEFT", -6, 0)
    header.status:SetPoint("LEFT", header, "LEFT", 204, 0)
    header.status:SetJustifyH("RIGHT")
    header.status:SetWordWrap(false)
    local hit = CreateFrame("Button", nil, header)
    hit:SetPoint("TOPLEFT", header.status, "TOPLEFT", 0, 4)
    hit:SetPoint("BOTTOMRIGHT", header.status, "BOTTOMRIGHT", 0, -4)
    hit:SetScript("OnEnter", function(self) ns.ShowScanTooltip(self) end)
    hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hit:SetScript("OnClick", function(self) ns.ReadNow(); ns.RefreshScanStatus(); ns.ShowScanTooltip(self) end)
    header.statusButton = hit
    ns.SetStatusText(header)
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
        -- As wide as its name needs, with room either side.
        local needed = ns.TextWidth(button.label)
        local width = math.max(94, needed and math.ceil(needed + 18) or 94)
        button:SetWidth(width)
        button:SetScript("OnClick", function() ns.ShowAuctionTab(tab.key) end)
        header[tab.key .. "Tab"] = button
        x = x + width + 4
    end
    -- The price status takes what's left after the tabs.
    header.status:SetPoint("LEFT", header, "LEFT", x + 6, 0)
end

function ns.SetStatusText(header)
    local text, r, g, b = ns.ScanStatus()
    header.status:SetText(text or "")
    header.status:SetTextColor(r or 0.75, g or 0.75, b or 0.75)
    return text
end

function ns.ShowScanTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText("Auction prices", 1, 0.82, 0)
    for _, line in ipairs(ns.ScanTooltipLines()) do
        GameTooltip:AddLine(line[1], line[2], line[3], line[4], true)
    end
    GameTooltip:Show()
end

-- Keeps the status in the headers current while the window is open (and
-- its tooltip, while you hover it).
local function RefreshStatus()
    local text
    for _, key in ipairs({ "lists", "mine" }) do
        local panel = key == "mine" and ns.MinePanel() or ns.ShoppingPanel()
        if panel and panel:IsShown() and panel.header and panel.header.status then
            text = ns.SetStatusText(panel.header)
            local hit = panel.header.statusButton
            if hit and GameTooltip.GetOwner and GameTooltip:GetOwner() == hit and GameTooltip:IsShown() then
                ns.ShowScanTooltip(hit)
            end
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
        ns.Try("RefreshStatus", RefreshStatus)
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
    if key == "mine" then ns.Try("RefreshMine", ns.RefreshMine) else ns.Try("RefreshShopping", ns.RefreshShopping) end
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
        if ns.Active() and ns.db.amShown ~= false and not (ns.H and ns.H.Wanted()) then ns.ShowAuctionTab(ns.db.amTab or "lists") end
    else
        ns.CloseAuctionWindow(false)
    end
end)
