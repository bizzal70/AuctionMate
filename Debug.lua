local addonName, ns = ...

-- The test builds' recorder. NOT for public releases: put a # in front of
-- Debug.lua in the TOC and all of this is gone (nothing else calls it;
-- tests/run.py fails a public version that still lists it).
--
-- Notes what the window does, into db.debugLog in the saved data (written
-- when you log out or /reload): screens and sizes, presses and whether the
-- controller's cursor was on what was pressed, what was asked of the auction
-- house and how long it took to answer, posts and purchases, errors, blocked
-- calls, slow work, and words that don't fit. No other players' names.

local H = ns.H
local KEEP = 800
local SLOW = 15              -- milliseconds

local held = {}              -- before the saved data is there
local session
local asked                  -- { what, when }: the last look-up out
local padActive = false

local unsaved, marked = 0, false   -- notes since the last /reload, and whether a bug was marked
local function Log(kind, ...)
    unsaved = unsaved + 1
    local parts = { kind }
    for index = 1, select("#", ...) do parts[#parts + 1] = tostring((select(index, ...))) end
    local line = ("%s %.2f %s"):format(session or "?", GetTime(), table.concat(parts, " | "))
    local store = ns.db and ns.db.debugLog
    if type(store) ~= "table" then held[#held + 1] = line; return end
    store[#store + 1] = line
    -- Trimmed a lot at a time, not on every line.
    if #store > KEEP + 200 then
        local kept = {}
        for index = #store - KEEP + 1, #store do kept[#kept + 1] = store[index] end
        ns.db.debugLog = kept
    end
end
ns.DebugLog = Log

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
end
local function Round(value) return type(value) == "number" and math.floor(value * 100 + 0.5) / 100 or value end
local function Clock() return debugprofilestop and debugprofilestop() or 0 end

-- The running state (db.debugState): what has been used, on which screen,
-- by controller or mouse (touch counts as mouse), how often it worked, and
-- in which version. tools/state.py turns it into a report.
local input = "mouse"
local function Version() return tostring(C_AddOns and Safe(C_AddOns.GetAddOnMetadata, addonName, "Version") or "?") end
local function State()
    local state = type(ns.db.debugState) == "table" and ns.db.debugState or {}
    ns.db.debugState = state
    local width, height = Safe(GetPhysicalScreenSize)
    local screen = tostring(width) .. "x" .. tostring(height)
    state[screen] = type(state[screen]) == "table" and state[screen] or { features = {} }
    local device = state[screen]
    device.version, device.seen = Version(), time()
    device.uiScale = Round(Safe(UIParent.GetEffectiveScale, UIParent))
    device.controllerUI = H.PadUI()
    device.size, device.roomy = ns.db.houseSize, H.IsRoomy()
    return device
end
local function Feature(name, bad)
    if not ns.db then return end
    local features = State().features
    local key = name .. " / " .. input
    local entry = features[key] or { ok = 0, bad = 0 }
    features[key] = entry
    if bad then entry.bad, entry.lastBad = entry.bad + 1, type(bad) == "string" and bad or nil else entry.ok = entry.ok + 1 end
    entry.version, entry.last = Version(), time()
end
ns.DebugFeature = Feature

-- What the window looks like now.
local function Snapshot(why)
    local frame = H.Frame()
    local width, height = Safe(GetPhysicalScreenSize)
    Log("state", why, "screen " .. tostring(width) .. "x" .. tostring(height),
        "ui " .. tostring(Round(Safe(UIParent.GetWidth, UIParent))) .. "x" .. tostring(Round(Safe(UIParent.GetHeight, UIParent))),
        "ui scale " .. tostring(Round(Safe(UIParent.GetEffectiveScale, UIParent))),
        "window " .. tostring(Round(frame and Safe(frame.GetWidth, frame))) .. "x" .. tostring(Round(frame and Safe(frame.GetHeight, frame)))
            .. " at scale " .. tostring(Round(frame and Safe(frame.GetScale, frame))),
        "left " .. tostring(Round(frame and Safe(frame.GetLeft, frame))), "top " .. tostring(Round(frame and Safe(frame.GetTop, frame))),
        "fps " .. tostring(Round(Safe(GetFramerate))), "tab " .. tostring(H.Current()), "pad active " .. tostring(padActive), H.Info())
end

-- Words cut short and things outside the window, each once a session.
local told = {}
local function Tell(kind, what, where)
    local key = kind .. what
    if told[key] then return end
    told[key] = true
    Log(kind, where, what)
end
local function Audit()
    local frame = H.Frame()
    if not (frame and frame:IsShown()) then return end
    local left, right = Safe(frame.GetLeft, frame), Safe(frame.GetRight, frame)
    local top, bottom = Safe(frame.GetTop, frame), Safe(frame.GetBottom, frame)
    if not (type(left) == "number" and type(right) == "number" and type(top) == "number" and type(bottom) == "number") then return end
    local tab, seen = tostring(H.Current()), 0
    local function Words(region)
        return region.GetText and Safe(region.GetText, region) or nil
    end
    local function Walk(parent, scrolled)
        seen = seen + 1
        if seen > 2500 then return end
        for _, region in ipairs({ parent:GetRegions() }) do
            if region.IsTruncated and Safe(region.IsVisible, region) and Safe(region.IsTruncated, region) then
                local text = Words(region)
                if type(text) == "string" then Tell("cut short", text, tab .. (H.IsRoomy() and " large" or " small")) end
            end
        end
        for _, child in ipairs({ parent:GetChildren() }) do
            if Safe(child.IsVisible, child) then
                local inScroll = scrolled or Safe(child.GetObjectType, child) == "ScrollFrame"
                local l, r, t, b = Safe(child.GetLeft, child), Safe(child.GetRight, child), Safe(child.GetTop, child), Safe(child.GetBottom, child)
                if not inScroll and type(l) == "number" and type(r) == "number" and type(t) == "number" and type(b) == "number"
                        and (l < left - 1 or r > right + 1 or t > top + 1 or b < bottom - 1) then
                    local label = rawget(child, "label")
                    Tell("outside", label and Words(label) or "a piece", tab)
                end
                Walk(child, inScroll)
            end
        end
    end
    Walk(frame, false)
end
local auditDue = false
local function AuditSoon()
    if auditDue or not (C_Timer and C_Timer.After) then return end
    auditDue = true
    C_Timer.After(0.6, function()
        auditDue = false
        local ok, why = pcall(Audit)
        if not ok then Log("audit failed", why) end
    end)
end

-- Every piece of the addon's work goes through ns.Try: presses, rows, and
-- anything slow or failed.
local Try = ns.Try
function ns.Try(where, fn, ...)
    local press = type(where) == "string" and (where == "row" or where:find("^press "))
    if press then
        local first, second = ...
        local target = where == "row" and second or first
        local cursor = type(SmartNavigation) == "table" and SmartNavigation.currentButton
        input = cursor ~= nil and cursor == target and "controller" or "mouse"
        local navigation = type(SmartNavigation) == "table" and SmartNavigation.currentButton
        Log(where, where == "row" and type(first) == "table" and (first.name or first.label) or "", "tab " .. tostring(H.Current()),
            navigation ~= nil and navigation == target and "controller cursor on it" or "no controller cursor")
    end
    local started = Clock()
    local results = { Try(where, fn, ...) }
    local took = Clock() - started
    if took > SLOW then Log("slow", where, ("%.0f ms"):format(took)) end
    if results[1] == false then Log("error", where, results[2]); Feature(tostring(where), tostring(results[2])) end
    if press then AuditSoon() end
    return (table.unpack or unpack)(results, 1, 12)
end

local function Wrap(name, after)
    local original = H[name]
    if type(original) ~= "function" then return end
    H[name] = function(...)
        local a, b = original(...)
        pcall(after, ...)
        return a, b
    end
end
Wrap("ShowTab", function(key) Log("tab", key); Feature("tab " .. tostring(key)); AuditSoon() end)
Wrap("Say", function(text, bad) if text and text ~= "" then Log(bad and "said (bad)" or "said", text) end end)
Wrap("Search", function(words)
    Log("search", words, "filters " .. tostring(H.FiltersSet()))
    Feature("search")
    if H.FiltersSet() > 0 then Feature("search with filters") end
end)
Wrap("SellLocation", function() Feature("right-click a bag item to sell") end)
Wrap("SearchFor", function() Feature("find it, from a list") end)
local List = H.List
function H.List(...)
    local list = List(...)
    if list and list.bar then list.bar:HookScript("OnMouseDown", function() input = "mouse"; Feature("scroll bar") end) end
    return list
end
local Check = ns.CheckAuctions
function ns.CheckAuctions(...)
    Feature("check for undercuts")
    return Check(...)
end
local Add = ns.AddToList
function ns.AddToList(...)
    Feature("add to a list")
    return Add(...)
end
Wrap("OpenItem", function(entry) Feature("open an item"); Log("open item", entry.itemID, entry.name) end)
Wrap("PickSell", function(entry) if entry then Feature("pick something to sell") end; Log("pick to sell", entry and entry.itemID, entry and entry.name, entry and entry.commodity and "stackable" or "not stackable") end)
Wrap("PadAttach", function() Log("controller", H.padLog) end)
Wrap("Back", function() input = "controller"; Feature("back with B"); Log("back") end)
Wrap("UseGame", function(yes) Feature(yes and "swap to the game's window" or "swap back"); Log("game's window", yes) end)

-- What is asked of the auction house. Hooks only watch.
local LOOKUPS = { SendBrowseQuery = true, SendSearchQuery = true, SendSellSearchQuery = true, QueryOwnedAuctions = true }
for _, name in ipairs({ "SendBrowseQuery", "SendSearchQuery", "SendSellSearchQuery", "QueryOwnedAuctions", "PostItem", "PostCommodity",
        "ConfirmPostItem", "ConfirmPostCommodity", "PlaceBid", "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase",
        "CancelCommoditiesPurchase", "CancelAuction" }) do
    if hooksecurefunc and C_AuctionHouse and type(C_AuctionHouse[name]) == "function" then
        pcall(hooksecurefunc, C_AuctionHouse, name, function(first, ...)
            if LOOKUPS[name] then
                asked = { name, GetTime() }
                local ready = C_AuctionHouse.IsThrottledMessageSystemReady and Safe(C_AuctionHouse.IsThrottledMessageSystemReady)
                Log("ask", name, type(first) == "table" and first.itemID or "", "ready after " .. tostring(ready))
            else
                local values = {}
                for index = 1, select("#", ...) do values[#values + 1] = tostring((select(index, ...))) end
                Log("call", name, type(first) == "table" and "item" or first, table.concat(values, " "))
            end
        end)
    end
end

-- "Bug" in the header: a screenshot and everything about this moment, for
-- a controller with no keyboard by it.
local bugButton, saveButton
local function Mark(words)
    local state = State()
    state.marks = state.marks or {}
    table.insert(state.marks, { at = time(), version = Version(), tab = H.Current(), words = words and words ~= "" and words or nil })
    while #state.marks > 40 do table.remove(state.marks, 1) end
    marked = true
    Snapshot("marked: " .. (words and words ~= "" and words or "Bug button"))
    told = {}
    pcall(Audit)
    local target = type(SmartNavigation) == "table" and SmartNavigation.currentButton
    local label = type(target) == "table" and (target.label or target.name)
    Log("cursor on", type(label) == "table" and label.GetText and Safe(label.GetText, label) or tostring(label))
    if Screenshot then pcall(Screenshot) end
    H.Say("Noted, with a screenshot. /reload or log out to save the notes.")
end
Wrap("Open", function()
    if not bugButton and H.Frame() and H.sizeButton then
        bugButton = H.Button(H.Frame(), "Bug", 46, function() Mark() end)
        bugButton:SetPoint("RIGHT", H.sizeButton, "LEFT", -6, 0)
        if H.sizeButton.GetFrameLevel then bugButton:SetFrameLevel((tonumber(H.sizeButton:GetFrameLevel()) or 1) + 1) end
        saveButton = H.Button(H.Frame(), "Save", 50, function() ReloadUI() end)
        saveButton:SetPoint("RIGHT", bugButton, "LEFT", -6, 0)
        saveButton:SetFrameLevel((tonumber(H.sizeButton:GetFrameLevel()) or 1) + 1)
        H.Layout()
    end
    for _, name in ipairs({ "AuctionMateHousePrev", "AuctionMateHouseNext" }) do
        local button = _G[name]
        if button and not button.noted then
            button.noted = true
            button:HookScript("OnClick", function() input = "controller"; Feature("LB and RB tabs") end)
        end
    end
    Feature("open the window")
    Snapshot("opened")
    AuditSoon()
end)

-- "Reload now": the notes reach the disk only at a /reload or logging out.
-- It asks on leaving the auctioneer with a bug marked or a good few notes,
-- and every ten minutes of play while there are any worth saving. Never in
-- combat, and never over the window (its own Save turns gold instead).
local EVERY, LEAVING, WORTH = 600, 60, 25
local banner, bannerText, nextAsk
local function Due(leaving)
    if marked then return true end
    if leaving then return unsaved >= LEAVING end
    return unsaved >= WORTH and GetTime() >= nextAsk
end
local function HideBanner() if banner then banner:Hide() end end
local function ShowBanner()
    if not banner then
        banner = CreateFrame("Frame", "AuctionMateReloadBanner", UIParent)
        banner:SetFrameStrata("DIALOG")
        banner:SetSize(460, 92)
        banner:SetPoint("TOP", 0, -90)
        banner:EnableMouse(true)
        ns.Fill(banner, 0.10, 0.07, 0.03, 0.96)
        ns.Outline(banner, 1)
        bannerText = H.Text(banner, "GameFontNormalLarge", "CENTER")
        bannerText:SetPoint("TOPLEFT", 12, -12)
        bannerText:SetPoint("TOPRIGHT", -12, -12)
        -- Sized here: not for the window's sizes to change.
        local reload = H.Button(banner, "Reload now", 180, function() ReloadUI() end, "go")
        reload:SetPoint("BOTTOMRIGHT", banner, "BOTTOM", -4, 10)
        local later = H.Button(banner, "Later", 120, function() nextAsk = GetTime() + EVERY; marked = false; HideBanner() end)
        later:SetPoint("BOTTOMLEFT", banner, "BOTTOM", 4, 10)
    end
    bannerText:SetText(("AuctionMate test: %d notes to save"):format(unsaved))
    banner:Show()
end
local function AskReload(leaving)
    if not (session and nextAsk) then return end
    local frame = H.Frame()
    local open = frame and frame:IsShown()
    local due = Due(leaving)
    if saveButton then saveButton.label:SetTextColor(1, due and 0.82 or 1, due and 0.2 or 1) end
    if open or (InCombatLockdown and InCombatLockdown()) then HideBanner(); return end
    if due and not (banner and banner:IsShown()) then ShowBanner() end
end
ns.DebugAskReload = AskReload
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(15, function() pcall(AskReload) end) end

local slash = SlashCmdList.AUCTIONMATE
SlashCmdList.AUCTIONMATE = function(text, ...)
    local command, rest = (text or ""):match("^%s*(%S*)%s*(.-)%s*$")
    if command == "bug" then
        Mark(rest)
    elseif command == "log" and rest == "clear" then
        ns.db.debugLog = {}
        ns.Print("The test notes are cleared.")
    elseif command == "log" then
        ns.Print(("%d test notes, saved when you /reload or log out. /auctionmate bug <what's wrong> adds one with a screenshot; /auctionmate log clear empties them."):format(#ns.db.debugLog))
    else
        return slash(text, ...)
    end
end

local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_LOGIN", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
        "AUCTION_HOUSE_BROWSE_FAILURE", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "OWNED_AUCTIONS_UPDATED",
        "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_POST_WARNING", "AUCTION_HOUSE_POST_ERROR", "AUCTION_HOUSE_SHOW_ERROR",
        "AUCTION_MULTISELL_START", "AUCTION_MULTISELL_UPDATE", "AUCTION_MULTISELL_FAILURE", "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_CANCELED",
        "COMMODITY_PRICE_UPDATED", "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
        "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_THROTTLED_MESSAGE_QUEUED", "GAME_PAD_ACTIVE_CHANGED", "GAME_PAD_CONNECTED",
        "GAME_PAD_DISCONNECTED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "PLAYER_REGEN_DISABLED", "PLAYER_LOGOUT" }) do
    pcall(events.RegisterEvent, events, event)
end
local ANSWERS = { AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = true, COMMODITY_SEARCH_RESULTS_UPDATED = true, ITEM_SEARCH_RESULTS_UPDATED = true,
    OWNED_AUCTIONS_UPDATED = true, AUCTION_HOUSE_BROWSE_FAILURE = true }
-- What an event says of a feature: its name, and whether it went wrong.
local RESULTS = {
    AUCTION_HOUSE_AUCTION_CREATED = { "post" }, AUCTION_HOUSE_POST_ERROR = { "post", true }, AUCTION_MULTISELL_FAILURE = { "post several", true },
    AUCTION_MULTISELL_START = { "post several" }, AUCTION_HOUSE_POST_WARNING = { "game's low price warning" },
    COMMODITY_PURCHASE_SUCCEEDED = { "buy stackable goods" }, COMMODITY_PURCHASE_FAILED = { "buy stackable goods", true },
    COMMODITY_PRICE_UNAVAILABLE = { "buy stackable goods", true }, AUCTION_HOUSE_PURCHASE_COMPLETED = { "buy gear" },
    AUCTION_CANCELED = { "cancel an auction" }, AUCTION_HOUSE_SHOW_ERROR = { "auction house error", true },
    AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED = { "look-up dropped", true }, AUCTION_HOUSE_BROWSE_FAILURE = { "search", true },
    ADDON_ACTION_BLOCKED = { "blocked", true }, ADDON_ACTION_FORBIDDEN = { "blocked", true },
}
local function Note(event, first, second)
    if event == "PLAYER_LOGIN" then
        session = date and date("%m%d-%H%M") or "?"
        local old = type(ns.db.debugLog) == "table" and ns.db.debugLog or {}
        ns.db.debugLog = old
        for _, line in ipairs(held) do old[#old + 1] = line end
        held = {}
        local _, _, _, toc = Safe(GetBuildInfo)
        unsaved, marked, nextAsk = 0, false, GetTime() + EVERY
        Log("login", "version " .. tostring(C_AddOns and Safe(C_AddOns.GetAddOnMetadata, addonName, "Version")), "toc " .. tostring(toc),
            "controller on " .. tostring(C_GamePad and Safe(C_GamePad.IsEnabled)), "JunkMate " .. tostring(ns.JunkMateLoaded()),
            "Auctionator " .. tostring(ns.AuctionatorLoaded()))
        return
    end
    if not session then return end
    if event == "PLAYER_REGEN_DISABLED" then HideBanner() end
    if event == "GAME_PAD_ACTIVE_CHANGED" then padActive = first and true or false end
    -- Outside the auction house only what's about blocked calls is wanted.
    local frame = H.Frame()
    local blocked = event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN"
    if blocked and first ~= addonName then return end
    if not blocked and event ~= "AUCTION_HOUSE_SHOW" and event ~= "AUCTION_HOUSE_CLOSED" and not (frame and frame:IsShown()) then return end
    local result = RESULTS[event]
    if result then Feature(result[1], result[2] and (event .. " " .. tostring(blocked and second or first)) or nil) end
    local extra = ""
    if ANSWERS[event] and asked then
        extra = ("%.2f s after %s"):format(GetTime() - asked[2], asked[1])
        asked = nil
    end
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        local list = Safe(C_AuctionHouse.GetBrowseResults)
        extra = extra .. " | " .. (type(list) == "table" and #list or 0) .. " results"
    end
    if event == "AUCTION_HOUSE_CLOSED" then
        if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
            Safe(UpdateAddOnMemoryUsage)
            extra = ("memory %.0f KB"):format(tonumber(Safe(GetAddOnMemoryUsage, addonName)) or 0)
        end
    end
    if event == "AUCTION_HOUSE_CLOSED" and C_Timer and C_Timer.After then C_Timer.After(1, function() pcall(AskReload, true) end) end
    Log("event " .. event, type(first) == "table" and first.itemID or first, type(second) ~= "table" and second or "", extra)
end
events:SetScript("OnEvent", function(_, event, ...) pcall(Note, event, ...) end)
