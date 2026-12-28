local _, ns = ...

-- The Upgrades tab, for the character you're on: what your SecondOpinion
-- plan wants first (its open gear goals, your AI's picks on top), then the
-- best buy for every other slot, by your talents and your gold, or why
-- there is none (Upgrades.lua finds them; ns.BestBuys chooses). Without a
-- plan it's the best buy for every slot. Press an item to search for it on
-- the Buy tab.

local H = ns.H

do
    local view = {}
    H.AddView("gear", nil)
    local list, summary, sub, againButton, lessButton, moreButton, modeButton, maxText
    local shown              -- the last result
    local lastWaiting, retries, stuck = nil, 0, 0
    local timer = false      -- a look-again is due
    local opened             -- when the tab was opened: the cursor goes to the first row once
    local BLUE, GREY, GOLD, OVER = "|cff66ccff", "|cff999999", "|cffffd100", "|cffff9040"

    local function Owned(id)
        local count = C_Item and C_Item.GetItemCount and H.Call(C_Item.GetItemCount, id) or (GetItemCount and GetItemCount(id))
        return (tonumber(count) or 0) > 0
    end

    -- What SecondOpinion would add, as the list's last line.
    local HINT = {
        ["no SecondOpinion"] = "Want an AI to choose? With the free SecondOpinion addon, its picks come first here.",
        ["no plan"] = "SecondOpinion has no plan for this character yet: press Ask my AI there, and its picks come first here.",
        ["no gear goals"] = "Your SecondOpinion plan has no gear steps: ask your AI for some, and they come first here.",
        ["all met"] = "You meet every gear goal in your SecondOpinion plan. Ask your AI for the next ones.",
    }

    -- A slot with nothing to press: why, in a few words.
    local WHY = {
        hands = "your two-hander uses both hands",
        wait = "still looking...",
        nothing = "nothing for sale beats what you wear",
        none = "none for sale that you can wear",
    }

    -- One line for a slot: { best = state, word, top, ... the item's own }.
    local function Line(row, met)
        if not row.item then
            return { head = ("%s%s%s: %s|r"):format(GREY, row.word, met and " (plan met)" or "", WHY[row.state] or "") }
        end
        local line = {}
        for key, value in pairs(row.item) do line[key] = value end
        line.best, line.word, line.top, line.met, line.goal, line.pick = row.state, row.word, row.top, met, nil, nil
        line.dear = row.dear or row.state == "over"
        return line
    end

    local function Rows(result)
        local rows = {}
        local max = ns.UpgradeMax()
        local best, buys, total = {}, 0, 0
        local order = ns.BestBuys(result, max, ns.UpgradeMode(), ns.BagUpgrades(result))
        for _, row in ipairs(order) do best[row.slot] = row end
        local bySlot = {}
        for _, item in ipairs(result.list) do
            -- Over what you want to spend: only your AI's own picks stay.
            if item.pick or not max or item.price <= max then
                bySlot[item.slot] = bySlot[item.slot] or {}
                table.insert(bySlot[item.slot], item)
            end
        end
        -- The plan's open goals.
        local goals, place, planned, met = {}, {}, {}, {}
        for _, goal in ipairs(result.goals) do
            if goal.met then met[(goal.slot == 12 and 11) or (goal.slot == 14 and 13) or goal.slot] = true
            else goals[#goals + 1] = goal end
        end
        for index, slot in ipairs(ns.SLOT_ORDER) do place[slot] = index end
        table.sort(goals, function(a, b) return (place[a.slot] or 99) < (place[b.slot] or 99) end)
        for _, goal in ipairs(goals) do
            local worn = goal.worn and ("you wear " .. goal.worn) or goal.loading and "still loading what you wear" or "nothing worn"
            rows[#rows + 1] = { head = ("%s: item level %d+  %s(%s)|r"):format(goal.word, goal.itemLevel, GREY, worn) }
            local group = (goal.slot == 12 and 11) or (goal.slot == 14 and 13) or goal.slot
            if not planned[group] and not goal.loading then
                if bySlot[group] then
                    for _, item in ipairs(bySlot[group]) do rows[#rows + 1] = item end
                    buys, total = buys + 1, total + bySlot[group][1].price
                else
                    rows[#rows + 1] = { head = GREY .. "Nothing for sale meets it" .. (max and " for that much" or "") .. ".|r" }
                    -- The next best thing there is to say about the slot.
                    local row = best[group]
                    if row and row.item then
                        rows[#rows + 1] = Line(row)
                        if row.state == "buy" then buys, total = buys + 1, total + row.item.price end
                    end
                end
            end
            planned[group] = true
        end
        if #goals > 0 then rows[#rows + 1] = { head = "Best buy for your other slots" } end
        for _, row in ipairs(order) do
            if not planned[row.slot] then
                rows[#rows + 1] = Line(row, met[row.slot])
                if row.state == "buy" then buys, total = buys + 1, total + row.item.price end
            end
        end
        if HINT[result.noPlan or ""] then rows[#rows + 1] = { head = GREY .. HINT[result.noPlan] .. "|r" } end
        return rows, buys, total
    end

    local function Ago(when)
        if not when then return nil end
        local minutes = math.floor((time() - when) / 60)
        if minutes < 1 then return "just now" end
        if minutes < 60 then return minutes .. " min ago" end
        if minutes < 1440 then return math.floor(minutes / 60) .. " h ago" end
        return math.floor(minutes / 1440) .. " days ago"
    end

    local function Limit()
        local max, kind = ns.UpgradeMax()
        if kind == "any" then return "Any price" end
        return ("Up to %s each%s"):format(ns.MoneyText(max), kind == "all" and "  " .. GREY .. "(all you have)|r" or "")
    end

    local function Labels()
        maxText:SetText(Limit())
        modeButton:SetLabel(ns.UpgradeMode() == "biggest" and "Show: biggest upgrade" or "Show: best value")
    end

    local function Show(result)
        local waiting = result.waiting or 0
        if result ~= shown and waiting > 0 then
            stuck = lastWaiting and waiting >= lastWaiting and stuck + 1 or 0
            retries, lastWaiting = retries + 1, waiting
        end
        -- A few items never load: after a few looks that get no further,
        -- say what's known.
        local more = waiting > 0 and retries < 40 and stuck < 3
        result.settled = not more
        shown = result
        if H.Current() ~= "gear" or not list then return end
        Labels()
        local plan = result.plan
        local path = result.spec and ns.SpecWords(result.spec)
        local who = ("%s, level %d%s"):format(result.me and result.me.name or "you", result.level or 0,
            path and (", as " .. GOLD .. path .. "|r") or "")
        if plan and plan.open > 0 then
            summary:SetText(("Your SecondOpinion plan first, for %s"):format(who))
        else
            summary:SetText(("Best buy for each slot, for %s"):format(who))
        end
        local message, rows, buys, total
        if result.looked == 0 then
            message = "No auction prices yet: open the auction house a moment (a full read starts), or search for things."
            rows = {}
        else
            rows, buys, total = Rows(result)
        end
        local bits = {}
        if (buys or 0) > 0 then bits[1] = ("%d to buy, about %s for %s"):format(buys, ns.MoneyText(total), buys == 1 and "it" or "all") end
        local state = ns.PriceState and ns.PriceState()
        if state and state.reading then bits[#bits + 1] = "reading prices now"
        else
            local ago = state and Ago(state.finished)
            if ago then bits[#bits + 1] = "prices read " .. ago end
        end
        if more then bits[#bits + 1] = ("%d items still loading"):format(result.waiting) end
        sub:SetText(table.concat(bits, "; "))
        list:SetItems(rows, message, true)
        -- Up from the first line you can press goes to the buttons.
        local first
        for index, row in ipairs(list.rows) do
            local item = row:IsShown() and row.item
            if row.padPins then row.padPins.UP = nil end
            if not first and item and not item.head then first = index; H.PadJump(row, "UP", modeButton) end
        end
        H.PadJump(modeButton, "DOWN", first and list.rows[first] or nil)
        -- The cursor starts on the first item, unless you've been here a while.
        local now = GetTime and GetTime() or 0
        if opened and first then
            if now - opened < 1.5 then H.PadRefresh(list.rows[first]) end
            opened = nil
        end
        -- The game is loading some items: look again while that gets
        -- anywhere (only those items are looked at again).
        if timer or not (C_Timer and C_Timer.After) then return end
        -- Or prices are being read: look again when they're in.
        if not more and not (state and state.reading) then return end
        timer = true
        C_Timer.After(more and 1.5 or 3, function()
            timer = false
            if H.Current() ~= "gear" or not shown then return end
            if more then ns.ForgetUpgrades() end
            H.RefreshGear()
        end)
    end

    function H.RefreshGear()
        if H.Current() ~= "gear" or not list then return end
        if not shown then list:SetItems({}, "Looking through the prices...") end
        ns.FindUpgrades(function(result) ns.Try("ShowUpgrades", Show, result) end, true)
    end

    -- The limit or the choice changed: the same items, chosen again.
    local function Again()
        Labels()
        if shown then Show(shown) end
    end

    local function Step(by)
        if not ns.StepUpgradeMax(by) then
            H.Say(by > 0 and "No limit already." or "That's the lowest.")
            return
        end
        Again()
        local max, kind = ns.UpgradeMax()
        H.Say(kind == "any" and "Any price." or kind == "all" and "Up to all you have."
            or ("Up to %s for one item."):format(ns.MoneyText(max)))
    end

    function view.build(_, parent)
        summary = H.Text(parent, "GameFontHighlight")
        summary:SetPoint("TOPLEFT", 4, -2)
        sub = H.Text(parent, "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -4)
        sub:SetTextColor(0.65, 0.65, 0.65)
        againButton = H.Button(parent, "Look again", 130, function()
            ns.ForgetSpec(); ns.ForgetUpgrades(true); shown, lastWaiting, retries, stuck = nil, nil, 0, 0; H.RefreshGear()
        end, "go")
        H.PadGlyph(againButton, 1)
        againButton:SetPoint("TOPRIGHT", 0, 0)
        summary:SetPoint("RIGHT", againButton, "LEFT", -10, 0)
        sub:SetPoint("RIGHT", againButton, "LEFT", -10, 0)
        summary:SetWordWrap(false)
        sub:SetWordWrap(false)
        -- What to choose by: how much, and value or size.
        modeButton = H.Button(parent, "Show: best value", 200, function()
            local biggest = ns.UpgradeMode(ns.UpgradeMode() == "biggest" and "value" or "biggest") == "biggest"
            Again()
            H.Say(biggest and "The best your gold buys."
                or "Nearly as good, for less.")
        end)
        lessButton = H.Button(parent, "Less", 70, function() Step(-1) end)
        moreButton = H.Button(parent, "More", 70, function() Step(1) end)
        maxText = H.Text(parent, "GameFontHighlight", "CENTER")
        maxText:SetWordWrap(false)
        list = H.List(parent, {
            icon = true, nameTitle = "Item (press to find it on the Buy tab)",
            columns = {
                { key = "change", title = "What it changes", width = 330 },
                { key = "wear", title = "Wear", width = 70 },
                { key = "price", title = "Price", width = 130 },
            },
            fill = function(row, item)
                row.icon:SetTexture(item.icon or (C_Item and H.Call(C_Item.GetItemIconByID, item.id)))
                row.name:SetTextColor(H.QualityColor(item.quality or 1))
                row.change:SetText(ns.CompareText(item.result))
                if item.best then
                    row.name:SetText(("%s%s|r  %s"):format("|cffd9d9d9", item.word, item.name))
                    local wait = item.best == "over" or item.best == "level"
                    row.icon:SetDesaturated(wait)
                    if item.best == "bag" then
                        row.wear:SetText("|cff66ff66now|r")
                        row.price:SetText(BLUE .. "in your bags|r")
                    else
                        row.wear:SetText(item.soon and (GOLD .. "at " .. item.from .. "|r") or "|cff66ff66now|r")
                        row.price:SetText((item.dear and OVER .. "from|r " or "") .. ns.ShortMoney(item.price))
                    end
                    return
                end
                row.name:SetText(("%s%s  %sitem level %d|r"):format(item.pick and BLUE .. "AI pick|r  " or "", item.name, GREY, item.itemLevel or 0))
                -- Already yours (bought, looted): say so, rather than "for sale".
                row.wear:SetText(Owned(item.id) and BLUE .. "in bags|r" or "|cff66ff66now|r")
                if not item.listed and not item.priceOther then row.price:SetText(GREY .. "not for sale now|r")
                else row.price:SetText((item.priceOther and GREY .. "from|r " or "") .. ns.ShortMoney(item.price)) end
            end,
            click = function(item)
                if item.best == "bag" then
                    H.Say("Yours: equip it from your bags.")
                    return
                end
                local plain = C_Item and C_Item.GetItemInfo and H.Call(C_Item.GetItemInfo, item.id) or nil
                H.SearchFor(item.name, item.id, type(plain) == "string" and plain or nil,
                    { key = item.key, price = item.listed and item.price or nil })
            end,
            tip = function(item, row)
                H.Tip(row, function(tip)
                    -- Why it's here: first on the strip, under the item on a tooltip.
                    local Why = tip.First or tip.AddLine
                    if item.link and item.link:find("|H", 1, true) then tip:SetHyperlink(item.link) else tip:SetItemByID(item.id) end
                    tip:AddLine(" ")
                    -- SecondOpinion 0.10.0+ adds its reason to every item tooltip.
                    if item.goal and type(SecondOpinion_PlanMatch) ~= "function" then
                        for index, line in ipairs(ns.UpgradeReason(item) or {}) do
                            Why(tip, line, index == 1 and 0.4 or 0.85, index == 1 and 0.8 or 0.85, index == 1 and 1 or 0.85, true)
                        end
                    end
                    if item.best == "bag" then Why(tip, "As good as anything you could buy, and yours already: equip it.", 0.4, 0.8, 1, true)
                    elseif item.best == "over" then Why(tip, "The cheapest upgrade for this slot, over your limit. Press More to raise it.", 1, 0.56, 0.25, true)
                    elseif item.top then
                        Why(tip, ("Nearly as good as the biggest upgrade, %s (%s), for less."):format(item.top.name, ns.MoneyText(item.top.price)), 0.4, 1, 0.4, true)
                    end
                    if item.met then Why(tip, "You meet your plan's goal for this slot; this would beat what you wear.", 0.4, 0.8, 1, true) end
                    -- Said already, higher up, when the game's own comparison isn't shown.
                    if not H.compared then tip:AddLine(ns.CompareText(item.result), 1, 1, 1, true) end
                    if not H.compared and item.result.instead and not item.result.empty then tip:AddLine("Instead of " .. item.result.instead, 0.6, 0.6, 0.6) end
                    if not item.best and Owned(item.id) then Why(tip, "You have one in your bags: equip it to meet this goal.", 0.4, 0.8, 1, true) end
                    if item.soon then Why(tip, ("Nothing better for now. Buy this, wear it at level %d."):format(item.from), 1, 0.82, 0.3, true) end
                    if item.soon and item.dear then Why(tip, "Over your limit. Press More to raise it.", 1, 0.56, 0.25, true) end
                    if item.best == "bag" then return end
                    if item.priceOther then tip:AddLine(("This version not seen for sale yet, others from %s."):format(ns.MoneyText(item.price)), 0.8, 0.8, 0.8, true)
                    elseif not item.listed then tip:AddLine(("Not for sale when prices were last read. About %s (%s)."):format(ns.MoneyText(item.price), ns.PriceWord(item.priceFrom, nil, false, item.priceSeen)), 0.8, 0.8, 0.8, true) end
                end)
            end,
        })
        H.OnLayout(function(M)
            local top = -(M.button + 8)
            lessButton:ClearAllPoints(); lessButton:SetPoint("TOPLEFT", 0, top)
            maxText:ClearAllPoints(); maxText:SetPoint("LEFT", lessButton, "RIGHT", 6, 0); maxText:SetWidth(320)
            moreButton:ClearAllPoints(); moreButton:SetPoint("LEFT", maxText, "RIGHT", 6, 0)
            modeButton:ClearAllPoints(); modeButton:SetPoint("TOPRIGHT", 0, top)
            list.frame:SetPoint("TOPLEFT", 0, top - M.button - 8)
            list.frame:SetPoint("BOTTOMRIGHT", 0, 0)
        end)
        -- The buttons in a row, left to right, with the D-pad.
        H.PadJump(lessButton, "RIGHT", moreButton)
        H.PadJump(moreButton, "LEFT", lessButton)
        H.PadJump(moreButton, "RIGHT", modeButton)
        H.PadJump(modeButton, "LEFT", moreButton)
        H.PadJump(modeButton, "UP", againButton)
        H.PadJump(againButton, "DOWN", modeButton)
    end
    -- For a new player (PadHints.lua).
    H.AddTips("gear", {
        { id = "gear-max", text = "Less and More set the most you would spend on one item.", at = function() return moreButton end },
        { id = "gear-mode", text = "Best value is the cheapest that is nearly as good as the best. Press this for the biggest upgrade instead.", at = function() return modeButton end },
        { id = "gear-find", text = "Choose an item to find it on the Buy tab. Nothing is bought until you press Buy there.", at = function() return list.frame end },
    })

    function view.show()
        shown, lastWaiting, retries, stuck = nil, nil, 0, 0
        opened = GetTime and GetTime() or 0
        ns.ForgetSpec()
        Labels()
        H.RefreshGear()
    end
    function view.target() return modeButton end
    local target = H.View("gear")
    for key, value in pairs(view) do target[key] = value end
end
