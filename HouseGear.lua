local _, ns = ...

-- The Upgrades tab: gear with a price here that beats what one of your
-- characters wears, judged by their talent path (Upgrades.lua). Press one
-- to search for it on the Buy tab.

local H = ns.H

do
    local view = {}
    H.AddView("gear", nil)
    local list, summary, sub, forButton, againButton
    local chosen            -- the character's name; you when nil
    local shown              -- the last result

    local function Characters()
        local out = {}
        for _, char in ipairs(ns.MyCharacters()) do
            if char.me or type(char.gear) == "table" then out[#out + 1] = char end
        end
        return out
    end

    local function Chosen()
        local chars = Characters()
        for _, char in ipairs(chars) do if chosen and char.name == chosen then return char end end
        for _, char in ipairs(chars) do if char.me then return char end end
        return chars[1]
    end

    local function Who(char) return (not char or char.me) and "you" or char.name end
    local lastWaiting, retries = nil, 0

    local function Rows(result)
        local rows = {}
        local bySlot = {}
        for _, item in ipairs(result.list) do
            bySlot[item.slot] = bySlot[item.slot] or {}
            table.insert(bySlot[item.slot], item)
        end
        -- Plan goals first, then the slots in the order of the character sheet.
        local order = {}
        for _, s in ipairs(ns.SLOT_ORDER) do
            if bySlot[s] then
                local planned = result.goals and result.goals[s]
                order[#order + 1] = { slot = s, plan = planned and true or false }
            end
        end
        table.sort(order, function(a, b)
            if a.plan ~= b.plan then return a.plan end
            for index, s in ipairs(ns.SLOT_ORDER) do
                if s == a.slot then return true end
                if s == b.slot then return false end
            end
        end)
        for _, entry in ipairs(order) do
            local items = bySlot[entry.slot]
            local first = items[1]
            local head = first.slotWord
            local goal = result.goals and result.goals[entry.slot]
            if goal then head = head .. ("  |cff66ccff(your plan: item level %d or better)|r"):format(goal.itemLevel) end
            local instead = first.result.instead
            if first.result.empty then head = head .. "  |cff999999(nothing worn)|r"
            elseif instead then head = head .. "  |cff999999instead of " .. instead .. "|r" end
            rows[#rows + 1] = { head = head }
            for _, item in ipairs(items) do rows[#rows + 1] = item end
        end
        return rows
    end

    local function Ago(when)
        if not when then return nil end
        local minutes = math.floor((time() - when) / 60)
        if minutes < 1 then return "just now" end
        if minutes < 60 then return minutes .. " min ago" end
        if minutes < 1440 then return math.floor(minutes / 60) .. " h ago" end
        return math.floor(minutes / 1440) .. " days ago"
    end

    local function Show(result)
        shown = result
        if H.Current() ~= "gear" or not list then return end
        local char = result.char
        local path = result.spec and ns.SpecWords(result.spec)
        summary:SetText(("For %s%s%s, level %d: %s"):format(Who(char),
            (char and not char.me) and "|cffff9933 (another character, not you)|r" or "",
            path and (" as |cffffd100" .. path .. "|r") or "", result.level or 0,
            #result.list == 0 and "nothing better found" or (#result.list == 1 and "1 upgrade" or (#result.list .. " upgrades"))))
        local bits = {}
        if path and result.specFrom then bits[#bits + 1] = "path from " .. result.specFrom
        elseif not path and char and not char.me then bits[#bits + 1] = "log in on " .. char.name .. " once for their talent path" end
        bits[#bits + 1] = "judged by Wowhead's Forever stat priority"
        local state = ns.PriceState and ns.PriceState()
        local ago = state and Ago(state.finished)
        bits[#bits + 1] = ("%d items with a price%s"):format(result.looked or 0, ago and (", last full read " .. ago) or "")
        if (result.waiting or 0) > 0 then bits[#bits + 1] = ("%d still loading"):format(result.waiting) end
        sub:SetText(table.concat(bits, "; "))
        local message
        if not result.gearKnown then
            message = "Log in on " .. Who(char) .. " once so AuctionMate knows what they wear."
        elseif (result.looked or 0) == 0 then
            message = "No auction prices yet: open the auction house a moment (a full read starts), or search for things."
        else
            message = "Nothing for sale beats what " .. Who(char) .. (char and not char.me and " wears" or " wear")
                .. " for this path yet. Prices grow with each full read and search."
        end
        list:SetItems(Rows(result), message, true)
        forButton:SetLabel("For: " .. Who(char))
        -- The game is loading some items: look again a few times, while
        -- that gets anywhere (only those items are looked at again).
        local waiting = result.waiting or 0
        if waiting > 0 and retries < 6 and (not lastWaiting or waiting < lastWaiting) and C_Timer and C_Timer.After then
            retries, lastWaiting = retries + 1, waiting
            C_Timer.After(5, function()
                if H.Current() == "gear" and shown == result then ns.ForgetUpgrades(); H.RefreshGear() end
            end)
        end
    end

    function H.RefreshGear()
        if H.Current() ~= "gear" or not list then return end
        local char = Chosen()
        if not shown then list:SetItems({}, "Looking through the prices...") end
        ns.FindUpgrades(char, function(result) ns.Try("ShowUpgrades", Show, result) end)
    end

    function view.build(_, parent)
        summary = H.Text(parent, "GameFontHighlight")
        summary:SetPoint("TOPLEFT", 4, -2)
        sub = H.Text(parent, "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", summary, "BOTTOMLEFT", 0, -4)
        sub:SetTextColor(0.65, 0.65, 0.65)
        againButton = H.Button(parent, "Look again", 130, function()
            ns.ForgetSpec(); ns.ForgetUpgrades(); shown, lastWaiting, retries = nil, nil, 0; H.RefreshGear()
        end, "go")
        H.PadGlyph(againButton, 1)
        againButton:SetPoint("TOPRIGHT", 0, 0)
        forButton = H.Button(parent, "For: you", 150, function()
            local chars = Characters()
            if #chars < 2 then H.Say("Only this character's gear is known: log in on the others once."); return end
            local at = 1
            for index, char in ipairs(chars) do if char.name == (Chosen() or {}).name then at = index end end
            chosen = chars[at % #chars + 1].name
            shown, lastWaiting, retries = nil, nil, 0
            H.RefreshGear()
        end)
        forButton:SetPoint("RIGHT", againButton, "LEFT", -8, 0)
        summary:SetPoint("RIGHT", forButton, "LEFT", -10, 0)
        sub:SetPoint("RIGHT", forButton, "LEFT", -10, 0)
        summary:SetWordWrap(false)
        sub:SetWordWrap(false)
        list = H.List(parent, {
            icon = true, nameTitle = "Item (press to find it on the Buy tab)",
            columns = {
                { key = "change", title = "What it changes", width = 330 },
                { key = "wear", title = "Wear", width = 70 },
                { key = "price", title = "About", width = 120 },
            },
            fill = function(row, item)
                row.icon:SetTexture(item.icon or (C_Item and H.Call(C_Item.GetItemIconByID, item.id)))
                row.name:SetText((item.plan and "|cff66ccffPlan|r  " or "") .. item.name)
                row.name:SetTextColor(H.QualityColor(item.quality or 1))
                row.change:SetText(ns.CompareText(item.result))
                row.wear:SetText(item.soon and ("|cffffd100at " .. item.from .. "|r") or "|cff66ff66now|r")
                row.price:SetText(ns.MoneyText(item.price))
            end,
            click = function(item)
                H.Say(("Searching for %s."):format(item.name))
                H.SearchFor(item.name, item.id)
            end,
            tip = function(item, row)
                H.Tip(row, function(tip)
                    if item.link and item.link:find("|H", 1, true) then tip:SetHyperlink(item.link) else tip:SetItemByID(item.id) end
                    tip:AddLine(" ")
                    tip:AddLine(("%s: %s"):format(item.slotWord, ns.CompareText(item.result)), 1, 1, 1, true)
                    if item.result.instead and not item.result.empty then tip:AddLine("Instead of " .. item.result.instead, 0.6, 0.6, 0.6) end
                    if item.soon then tip:AddLine(("Buy now, wear at level %d."):format(item.from), 1, 0.82, 0.3) end
                    if item.plan then tip:AddLine("Meets a goal in your SecondOpinion plan.", 0.4, 0.8, 1) end
                    tip:AddLine(("About %s (%s)."):format(ns.MoneyText(item.price), ns.PriceWord(item.priceFrom, nil)), 0.8, 0.8, 0.8)
                end)
            end,
        })
        H.OnLayout(function(M)
            list.frame:SetPoint("TOPLEFT", 0, -(M.button + 10))
            list.frame:SetPoint("BOTTOMRIGHT", 0, 0)
        end)
    end
    function view.show()
        -- Always you first: another character only by pressing For.
        chosen, shown, lastWaiting, retries = nil, nil, nil, 0
        ns.ForgetSpec()
        H.RefreshGear()
        H.PadJump(list.rows[1], "UP", againButton)
    end
    function view.target() return againButton end
    function view.back()
        if chosen then chosen = nil; shown = nil; H.RefreshGear(); return true end
    end
    local target = H.View("gear")
    for key, value in pairs(view) do target[key] = value end
end
