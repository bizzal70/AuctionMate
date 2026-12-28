local _, ns = ...

-- The Upgrades tab: the gear steps of your SecondOpinion plan, for the
-- character you're on, and what's for sale that meets each (Upgrades.lua).
-- SecondOpinion owns the plan; this tab only shows it. Press an item to
-- search for it on the Buy tab.

local H = ns.H

do
    local view = {}
    H.AddView("gear", nil)
    local list, summary, sub, againButton
    local shown              -- the last result
    local lastWaiting, retries = nil, 0
    local function Owned(id)
        local count = C_Item and C_Item.GetItemCount and H.Call(C_Item.GetItemCount, id) or (GetItemCount and GetItemCount(id))
        return (tonumber(count) or 0) > 0
    end

    local WHY = {
        ["no SecondOpinion"] = "Let an AI pick your gear. SecondOpinion (free, by the same author) watches how you play and writes a report you give to any AI (ChatGPT, Claude, Gemini). The AI sends back a plan, and the gear it wants shows here: the items for sale that suit your talents, with the AI's own picks first. Get SecondOpinion (0.11.0 or later) on CurseForge.",
        ["no plan"] = "No SecondOpinion plan for this character yet. In SecondOpinion, press Ask my AI and ask for a plan with gear goals (a slot and an item level); they show here.",
        ["no gear goals"] = "Your SecondOpinion plan has no gear steps. Ask your AI for gear goals (a slot and an item level, like Main hand, item level 22) and they show here.",
        ["loading"] = "The game is still loading the gear you wear. One moment...",
        ["all met"] = "You meet every gear goal in your SecondOpinion plan. Ask your AI for the next ones.",
    }

    local function Rows(result)
        local rows, bySlot = {}, {}
        for _, item in ipairs(result.list) do
            bySlot[item.slot] = bySlot[item.slot] or {}
            table.insert(bySlot[item.slot], item)
        end
        local goals = {}
        for _, goal in ipairs(result.goals) do goals[#goals + 1] = goal end
        local order = {}
        for index, slot in ipairs(ns.SLOT_ORDER) do order[slot] = index end
        table.sort(goals, function(a, b)
            if a.met ~= b.met then return not a.met end
            return (order[a.slot] or 99) < (order[b.slot] or 99)
        end)
        local groupDone = {}
        for _, goal in ipairs(goals) do
            local worn = goal.worn and ("you wear " .. goal.worn) or goal.loading and "still loading what you wear" or "nothing worn"
            if goal.met then
                rows[#rows + 1] = { head = ("|cff66ff66Done|r  %s: item level %d+  |cff999999(%s)|r"):format(goal.word, goal.itemLevel, worn) }
            else
                rows[#rows + 1] = { head = ("%s: item level %d+  |cff999999(%s)|r"):format(goal.word, goal.itemLevel, worn) }
                local group = (goal.slot == 12 and 11) or (goal.slot == 14 and 13) or goal.slot
                local items = not groupDone[group] and bySlot[group] or nil
                groupDone[group] = true
                if goal.loading then
                    -- Nothing to say yet.
                elseif items then
                    for _, item in ipairs(items) do rows[#rows + 1] = item end
                else
                    rows[#rows + 1] = { head = "|cff999999   Nothing for sale yet that meets it and suits your path.|r" }
                end
            end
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
        local plan = result.plan
        local path = result.spec and ns.SpecWords(result.spec)
        if plan and plan.open > 0 then
            summary:SetText(("Your SecondOpinion plan (%s, %s): %d gear goal%s open"):format(tostring(plan.by or "your AI"),
                tostring(plan.written or "?"), plan.open, plan.open == 1 and "" or "s"))
        else
            summary:SetText("Your SecondOpinion plan's gear goals")
        end
        local me = result.me and result.me.name
        local bits = { ("for %s, level %d"):format(me and ("you (" .. me .. ")") or "you", result.level or 0)
            .. (path and (" as |cffffd100" .. path .. "|r") or "") }
        if result.looked > 0 then
            local state = ns.PriceState and ns.PriceState()
            local ago = state and Ago(state.finished)
            bits[#bits + 1] = ("%d items with a price%s"):format(result.looked, ago and (", last full read " .. ago) or "")
        end
        if (result.waiting or 0) > 0 then bits[#bits + 1] = ("%d still loading"):format(result.waiting) end
        sub:SetText(table.concat(bits, "; "))
        local message = WHY[result.noPlan or ""]
        if not message and result.looked == 0 then
            message = "No auction prices yet: open the auction house a moment (a full read starts), or search for things."
        end
        local rows = (result.noPlan == nil or result.noPlan == "all met") and Rows(result) or {}
        list:SetItems(rows, message, true)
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
        if not shown then list:SetItems({}, "Looking through the prices...") end
        ns.FindUpgrades(function(result) ns.Try("ShowUpgrades", Show, result) end)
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
        summary:SetPoint("RIGHT", againButton, "LEFT", -10, 0)
        sub:SetPoint("RIGHT", againButton, "LEFT", -10, 0)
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
                row.name:SetText(("%s%s  |cff999999item level %d|r"):format(item.pick and "|cff66ccffAI pick|r  " or "", item.name, item.itemLevel or 0))
                row.name:SetTextColor(H.QualityColor(item.quality or 1))
                row.change:SetText(ns.CompareText(item.result))
                -- Already yours (bought, looted): say so, rather than "for sale".
                row.wear:SetText(Owned(item.id) and "|cff66ccffin bags|r" or item.soon and ("|cffffd100at " .. item.from .. "|r") or "|cff66ff66now|r")
                row.price:SetText((item.priceOther and "|cff999999from|r " or "") .. ns.MoneyText(item.price))
            end,
            click = function(item)
                H.Say(("Searching for %s."):format(item.name))
                H.SearchFor(item.name, item.id)
            end,
            tip = function(item, row)
                H.Tip(row, function(tip)
                    if item.link and item.link:find("|H", 1, true) then tip:SetHyperlink(item.link) else tip:SetItemByID(item.id) end
                    tip:AddLine(" ")
                    -- SecondOpinion 0.10.0+ adds its reason to every item tooltip.
                    if type(SecondOpinion_PlanMatch) ~= "function" then
                        for index, line in ipairs(ns.UpgradeReason(item) or { "Meets a gear goal in your SecondOpinion plan." }) do
                            tip:AddLine(line, index == 1 and 0.4 or 0.85, index == 1 and 0.8 or 0.85, index == 1 and 1 or 0.85, true)
                        end
                    end
                    -- Said already, higher up, when the game's own comparison isn't shown.
                    if not H.compared then tip:AddLine(ns.CompareText(item.result), 1, 1, 1, true) end
                    if not H.compared and item.result.instead and not item.result.empty then tip:AddLine("Instead of " .. item.result.instead, 0.6, 0.6, 0.6) end
                    if Owned(item.id) then tip:AddLine("You have one in your bags: equip it to meet this goal.", 0.4, 0.8, 1, true) end
                    if item.soon then tip:AddLine(("Buy now, wear at level %d."):format(item.from), 1, 0.82, 0.3) end
                    if item.priceOther then tip:AddLine(("This version not seen for sale yet, others from %s."):format(ns.MoneyText(item.price)), 0.8, 0.8, 0.8, true)
                    else tip:AddLine(("About %s (%s)."):format(ns.MoneyText(item.price), ns.PriceWord(item.priceFrom, nil, false, item.priceSeen)), 0.8, 0.8, 0.8) end
                end)
            end,
        })
        H.OnLayout(function(M)
            list.frame:SetPoint("TOPLEFT", 0, -(M.button + 10))
            list.frame:SetPoint("BOTTOMRIGHT", 0, 0)
        end)
    end
    function view.show()
        shown, lastWaiting, retries = nil, nil, 0
        ns.ForgetSpec()
        H.RefreshGear()
        H.PadJump(list.rows[1], "UP", againButton)
    end
    function view.target() return againButton end
    local target = H.View("gear")
    for key, value in pairs(view) do target[key] = value end
end
