-- Where the D-pad goes (Pad.lua), on made-up layouts. Pure geometry: no
-- game needed. Boxes are given as left, top, width, height (y grows upward).

local ns = { H = {} }
local chunk = assert(loadfile(ADDON_DIR .. "/Pad.lua"))
chunk("Test", ns)
local Pad = ns.H.Pad

local failed = 0
local function check(ok, what)
    print((ok and "pass  " or "FAIL  ") .. what)
    if not ok then failed = failed + 1 end
end

local function B(name, l, t, w, h, part)
    return { l = l, t = t, r = l + w, b = t - h, w = w, h = h, cx = l + w / 2, cy = t - h / 2, frame = name, part = part }
end
local function Go(from, boxes, way, strict)
    local best = Pad.Best(from, boxes, way, strict)
    return best and best.frame
end

-- The bags as in the screenshot: groups side by side, slots 42 apart.
do
    local S = 37
    local quest1, quest2 = B("quest1", 8, 500, S, S), B("quest2", 50, 500, S, S)
    local gear = B("gear", 134, 500, S, S)
    local cons1, cons2 = B("cons1", 218, 500, S, S), B("cons2", 260, 500, S, S)
    local mat1, mat2 = B("mat1", 8, 441, S, S), B("mat2", 50, 441, S, S)
    local other = B("other", 134, 441, S, S)
    local free = {}
    for i = 1, 10 do free[i] = B("free" .. i, 8 + (i - 1) * 42, 382, S, S) end
    local search = B("search", 50, 560, 360, 20)
    local all = { quest1, quest2, gear, cons1, cons2, mat1, mat2, other, search }
    for _, f in ipairs(free) do all[#all + 1] = f end
    check(Go(mat2, all, "RIGHT", true) == "other", "bags: Right from the second material goes to Other, level with it")
    check(Go(other, all, "RIGHT", true) == nil, "bags: Right from the last of a row stays put (the game's own then decides)")
    check(Go(other, all, "DOWN", true) == "free4", "bags: Down from Other goes to the free slot straight below")
    check(Go(cons2, all, "DOWN", true) == "free7", "bags: Down from the second consumable skips the empty gap to the slot below it")
    check(Go(other, all, "UP", true) == "gear", "bags: Up from Other goes to Gear above it")
    check(Go(free[1], all, "UP", true) == "mat1", "bags: Up from the first free slot goes to the first material")
    check(Go(quest2, all, "UP", true) == "search", "bags: Up from the top row goes to the search box")
    check(Go(search, all, "DOWN", true) == "quest2", "bags: Down from the search box goes to the slot under its left end")
    check(Go(gear, all, "LEFT", true) == "quest2", "bags: Left from Gear goes to the quest item level with it")
end

-- A window: a list on the left, buttons on the right, a bar on top.
do
    local tabs = { B("tab1", 10, 600, 88, 30, "head"), B("tab2", 104, 600, 88, 30, "head"), B("close", 700, 600, 36, 30, "head") }
    local rows = {}
    for i = 1, 8 do rows[i] = B("row" .. i, 10, 550 - (i - 1) * 40, 400, 40, "page") end
    local post = B("post", 450, 300, 200, 40, "page")
    local price = B("price", 450, 500, 200, 30, "page")
    local all = { tabs[1], tabs[2], tabs[3], post, price }
    for _, r in ipairs(rows) do all[#all + 1] = r end
    check(Go(rows[1], all, "UP", false) == "tab1", "window: Up from a wide row goes to the tab over its left end, not the middle")
    check(Go(tabs[2], all, "DOWN", false) == "row1", "window: Down from a tab goes to the list under it")
    check(Go(rows[2], all, "RIGHT", false) == "price", "window: Right from a row goes to what is level with it")
    check(Go(rows[7], all, "RIGHT", false) == "post", "window: Right from a lower row goes to the button level with it")
    check(Go(post, all, "LEFT", false) == "row7", "window: Left from a button goes to the row level with it")
    check(Go(price, all, "DOWN", false) == "post", "window: Down from the price box goes to Post below it")
    check(Go(tabs[3], all, "DOWN", false) == "price", "window: Down from the close button reaches the right-hand panel")
    check(Go(tabs[3], all, "LEFT", false) == "tab2", "window: Left along the top bar stays on it")
    local foot = B("foot", 10, 100, 120, 30, "foot")
    local more = { post, foot }
    check(Go(post, more, "LEFT", false) == nil, "window: Left never jumps to a lower bar that isn't level")
end

-- The bank's Deposit tab: kinds on the left, a short list top right and
-- the big button bottom right.
do
    local kinds = {}
    for i = 1, 12 do kinds[i] = B("kind" .. i, 8, 600 - (i - 1) * 33, 280, 33, "page") end
    local items = { B("item1", 330, 590, 410, 33, "page"), B("item2", 330, 557, 410, 33, "page") }
    local put = B("put", 577, 250, 180, 36, "page")
    local all = { put, items[1], items[2] }
    for _, k in ipairs(kinds) do all[#all + 1] = k end
    check(Go(kinds[9], all, "RIGHT", false) == "put", "deposit: Right from a low kind goes to the button nearest its height, not the list far above")
    check(Go(kinds[2], all, "RIGHT", false) == "item2", "deposit: Right from a high kind goes to the list row level with it")
    check(Go(items[2], all, "DOWN", false) == "put", "deposit: Down from the list's last row reaches the button")
    check(Go(put, all, "LEFT", false) == "kind12", "deposit: Left from the button goes to the kind level with it")
end

-- The Buy page with its filters open (a cover over the results): from the
-- category list on the left the cursor can go into the filters.
do
    local function F(name, l, t, w, h, parent, kind)
        local f = { name = name, children = {}, kind = kind or "Button", parent = parent }
        if parent then parent.children[#parent.children + 1] = f end
        function f:IsVisible() return true end
        function f:IsObjectType(k) return k == self.kind end
        function f:GetScript() return nil end
        function f:GetChildren() return unpack(self.children) end
        function f:GetParent() return self.parent end
        function f:GetRect() if not w then return nil end return l, t - h, w, h end
        return f
    end
    local root = F("window", 0, 700, 800, 500, nil, "Frame")
    local page = F("page", 0, 650, 800, 450, root, "Frame")
    local weapons = F("weapons", 10, 600, 140, 30, page)
    local armor = F("armor", 10, 400, 140, 30, page)
    local search = F("search", 170, 640, 300, 30, page)
    local result = F("result", 170, 560, 600, 30, page)
    local panel = F("filters", 165, 600, 630, 420, page, "Frame")
    panel.padCover = true
    local common = F("common", 180, 595, 170, 30, panel)
    local level = F("level", 180, 450, 60, 30, panel)
    local go = F("go", 180, 230, 200, 30, panel)
    local sets = {}
    SMART_NAV_INPUT_DIRECTION = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }
    SmartNavigation_AddJumpNavigationOverride = function(button, way, to) sets[button.name .. way] = to and to.name end
    Pad.Work(weapons, root)
    check(sets["weapons3"] == nil and sets["weapons4"] == "common",
        "buy filters: Right from the category list goes into the open filters, not past them")
    Pad.Work(common, root)
    check(sets["common2"] == "level", "buy filters: Down inside the filters goes to the next filter")
    Pad.Work(level, root)
    check(sets["level2"] == "go", "buy filters: and on down to Search with these")
    check(sets["common3"] == "weapons", "buy filters: Left from the filters goes back to the category list")
    local hidden = false
    for _, to in pairs(sets) do if to == "result" then hidden = true end end
    check(not hidden, "buy filters: the results under the filters can't be reached")
    SMART_NAV_INPUT_DIRECTION, SmartNavigation_AddJumpNavigationOverride = nil, nil
end

if failed > 0 then error(failed .. " D-pad test(s) failed") end
