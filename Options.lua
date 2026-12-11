local addonName, ns = ...

-- A button on the game's Settings page that closes the Settings window and
-- then does `after`. It presses the Settings window's own Close button as a
-- secure click, so the close is the player's own, as if they had pressed it.
-- Closing it from addon code (HideUIPanel) can leave the controller stuck.
local function CloseSettingsThen(button, after)
    button:RegisterForClicks("AnyUp", "AnyDown")
    local function Arm()
        if InCombatLockdown and InCombatLockdown() then return end
        local close = SettingsPanel and SettingsPanel.CloseButton
        button:SetAttribute("type", close and "click" or nil)
        button:SetAttribute("clickbutton", close)
    end
    Arm()
    button:HookScript("OnShow", Arm)
    local last = -1
    button:SetScript("PostClick", function(...)
        local now = GetTime and GetTime() or 0
        if now - last < 0.3 then return end
        last = now
        after(...)
    end)
end

-- Settings, in the game's own Options > AddOns > AuctionMate: three rows,
-- drawn from plain colours. Everything here can also be set with
-- /auctionmate.

local ACCENT_R, ACCENT_G, ACCENT_B = 0.85, 0.63, 0.40
local rows = {}
local category

local function Fill(frame, r, g, b, a)
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
end

-- A row: a tick box (isTicked given) or a button that cycles a choice.
local function Row(parent, y, getText, isTicked, onClick)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(420, 26)
    row:SetPoint("TOPLEFT", 16, y)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.07)
    local label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    local mark
    if isTicked then
        local box = CreateFrame("Frame", nil, row)
        box:SetSize(14, 14)
        box:SetPoint("LEFT", 2, 0)
        Fill(box, 0, 0, 0, 0.5)
        mark = box:CreateTexture(nil, "ARTWORK")
        mark:SetPoint("TOPLEFT", 3, -3)
        mark:SetPoint("BOTTOMRIGHT", -3, 3)
        mark:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
        label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    else
        Fill(row, 1, 1, 1, 0.06)
        label:SetPoint("LEFT", 8, 0)
    end
    function row.Refresh()
        label:SetText(getText())
        if mark then mark:SetShown(isTicked() and true or false) end
    end
    row:SetScript("OnClick", function()
        onClick()
        for _, r in ipairs(rows) do r.Refresh() end
    end)
    rows[#rows + 1] = row
    return row
end

local panel = CreateFrame("Frame")
local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("AuctionMate")
local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
text:SetWidth(520)
text:SetJustifyH("LEFT")
text:SetText("Opens a clean auction house window in place of the game's. Fills in a price just under the lowest listing (never under your own) for what you sell, and warns before you post far below the usual price. Beside the profession window, shows what a craft costs and what it makes. Keeps shopping lists, and says which of your auctions are undercut. It never posts or buys anything itself.")
local note = panel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
note:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -8)
note:SetWidth(520)
note:SetJustifyH("LEFT")

Row(panel, -110, function() return "AuctionMate on: pricing, lists, your auctions, crafting costs, tooltips" end,
    function() return ns.db.enabled end,
    function() ns.db.enabled = not ns.db.enabled end)
Row(panel, -140, function() return "Price at: " .. ns.UndercutText() .. " listing (click to change)" end, nil,
    function() ns.NextUndercut() end)
Row(panel, -170, function() return "Warn when a price is far below the usual, or below what a vendor pays" end,
    function() return ns.db.warn end,
    function() ns.db.warn = not ns.db.warn end)
Row(panel, -200, function() return "Show crafting cost and profit beside the profession window" end,
    function() return ns.db.craft end,
    function() ns.db.craft = not ns.db.craft end)
Row(panel, -230, function() return "Read the whole auction house when it opens (JunkMate does it when installed)" end,
    function() return ns.db.scan end,
    function() ns.db.scan = not ns.db.scan end)

Row(panel, -260, function() return "AuctionMate's own auction house window, in place of the game's" end,
    function() return ns.db.house ~= false end,
    function() ns.db.house = ns.db.house == false end)

Row(panel, -290, function() return "Close the bags when that window opens (its Sell tab lists what is in them)" end,
    function() return ns.db.hideBags end,
    function() ns.db.hideBags = not ns.db.hideBags end)

-- Cycles: blue and better (the default) -> all gear -> off.
local function UsableByText()
    if ns.db.usableBy == false then return "Off" end
    return ns.db.usableByAll and "all gear" or "blue and better"
end
Row(panel, -320, function() return "Your characters on gear tooltips: " .. UsableByText() end, nil,
    function()
        if ns.db.usableBy == false then ns.db.usableBy, ns.db.usableByAll = true, false
        elseif not ns.db.usableByAll then ns.db.usableByAll = true
        else ns.db.usableBy, ns.db.usableByAll = false, false end
    end)

Row(panel, -350, function() return "On item tooltips, show the auction price (JunkMate or Auctionator does it when installed)" end,
    function() return ns.db.priceTooltip ~= false end,
    function() ns.db.priceTooltip = ns.db.priceTooltip == false end)

local openLists = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate,SecureActionButtonTemplate")
openLists:SetSize(200, 24)
openLists:SetPoint("TOPLEFT", 16, -386)
openLists:SetText("Open shopping lists")
CloseSettingsThen(openLists, function()
    ns.ShowShopping(true)
end)

local openMine = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate,SecureActionButtonTemplate")
openMine:SetSize(200, 24)
openMine:SetPoint("LEFT", openLists, "RIGHT", 8, 0)
openMine:SetText("Open your auctions")
CloseSettingsThen(openMine, function()
    ns.ShowMine(true)
end)

panel:SetScript("OnShow", function()
    if not ns.db then return end
    note:SetText(ns.AuctionatorLoaded() and "Auctionator is installed, so AuctionMate is staying out of its way: these settings take effect without it." or "")
    for _, row in ipairs(rows) do row.Refresh() end
end)

function ns.OptionRows() return rows end

function ns.OpenOptions()
    if category and Settings and Settings.OpenToCategory then
        local id = category.GetID and category:GetID() or category.ID
        if pcall(Settings.OpenToCategory, id) then return end
    end
    -- No settings window to open: say the settings in chat instead.
    ns.Print(("%s; prices at %s listing; warnings %s; crafting costs %s; reads the whole auction house %s. Type /auctionmate help for the commands."):format(
        ns.db.enabled and "On" or "Off", ns.UndercutText(), ns.db.warn and "on" or "off", ns.db.craft and "on" or "off",
        ns.JunkMateLoaded() and "through JunkMate" or (ns.db.scan and "on" or "off")))
end

if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    pcall(function()
        category = Settings.RegisterCanvasLayoutCategory(panel, "AuctionMate")
        Settings.RegisterAddOnCategory(category)
    end)
end
