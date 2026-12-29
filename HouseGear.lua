local _, ns = ...

-- The Upgrades tab, for the character you're on: what your SecondOpinion
-- plan wants first (its open gear goals, your AI's picks on top), then the
-- best buy for every other slot, by your talents and your gold, or why
-- there is none (Upgrades.lua finds them; ns.BestBuys chooses). Without a
-- plan it's the best buy for every slot. Press an item to search for it on
-- the Buy tab.
--
-- "For" shops for another of your characters instead: choose one from the
-- list, buy, and it's kept as theirs until they have it (Upgrades.lua).
--
-- "What to look for" is a short cheat sheet: which stats to look for, which
-- are fine and which to skip (ns.StatSheet, Specs.lua). Each row of the list
-- says what the item gives and takes for them (ns.GainLoss).

local H = ns.H

do
    local view = {}
    H.AddView("gear", nil)
    local list, summary, sub, againButton, lessButton, moreButton, modeButton, maxText, forButton, whyButton
    local who                -- one of ns.MyCharacters() to shop for; nil: you
    local choosing = false   -- the list shows your characters
    local explaining = false -- the list shows what the stats do
    local undo, undoAt       -- a gift pressed once: again looks for another
    function H.GearFor() return who end
    local shown              -- the last result
    local lastWaiting, stuck = nil, 0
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
        above = "the two-hander above uses both hands",
        wait = "still looking...",
        nothing = "nothing for sale beats what you wear",
        none = "none for sale that you can wear",
    }
    local WHY_THEM = {
        hands = "their two-hander uses both hands",
        above = WHY.above,
        wait = WHY.wait,
        nothing = "nothing for sale beats what they wear",
        none = "none for sale that they can wear",
    }

    -- One line for a slot: { best = state, word, top, ... the item's own }.
    local function Line(row, met)
        if not row.item then
            return { head = ("%s%s%s: %s|r"):format(GREY, row.word, met and " (plan met)" or "", (who and WHY_THEM or WHY)[row.state] or "") }
        end
        local line = {}
        for key, value in pairs(row.item) do line[key] = value end
        if row.state == "got" then line.gift = row.item end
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
        local days = math.floor(minutes / 1440)
        return days == 1 and "1 day ago" or days .. " days ago"
    end

    local function Limit()
        local max, kind = ns.UpgradeMax()
        if kind == "any" then return "Any price" end
        return ("Up to %s each%s"):format(ns.MoneyText(max), kind == "all" and "  " .. GREY .. "(all you have)|r" or "")
    end

    -- Your other characters here, the ones you can mail.
    local function Others()
        local others = {}
        for _, char in ipairs(ns.MyCharacters()) do if not char.me then others[#others + 1] = char end end
        return others
    end
    local function Labels()
        forButton:SetLabel("For: " .. (who and who.name or "you"))
        forButton:SetShown(who ~= nil or #Others() > 0)
        for _, button in ipairs({ lessButton, moreButton, modeButton, againButton }) do button:Allow(not choosing and not explaining) end
        forButton:Allow(not explaining)
        whyButton:Allow(not choosing)
        whyButton:SetLabel(explaining and "Back to upgrades" or "What to look for")
        local other = choosing or explaining
        list.nameHead:SetText(choosing and "Shop for" or explaining and "At a glance" or "Item (press to find it on the Buy tab)")
        list.heads.change:SetText(other and "" or "What it changes")
        list.heads.wear:SetText(other and "" or "Wear")
        list.heads.price:SetText(choosing and "Gear seen" or explaining and "" or "Price")
        maxText:SetText(Limit())
        modeButton:SetLabel(ns.UpgradeMode() == "biggest" and "Show: biggest upgrade" or "Show: best value")
    end

    -- Your characters, to choose from.
    local function ShowChoice()
        Labels()
        summary:SetText("Who are you shopping for?")
        sub:SetText("Upgrades go by the gear and talents they had when you last played them.")
        local rows = {}
        for _, char in ipairs(ns.MyCharacters()) do
            if char.me then table.insert(rows, 1, { char = char }) else rows[#rows + 1] = { char = char } end
        end
        list:SetItems(rows, "Log in to your other characters once to see them here.")
        local at
        for index, row in ipairs(rows) do if (who and who.key == row.char.key) or (not who and row.char.me) then at = index end end
        for _, row in ipairs(list.rows) do if row.padPins then row.padPins.UP = nil end end
        H.PadJump(list.rows[1], "UP", forButton)
        H.PadJump(forButton, "DOWN", list.rows[1])
        H.PadRefresh(list.rows[at or 1])
    end

    -- Which gear to look for, at a glance, for the one being shopped for.
    -- What each stat does is on the strip as the cursor comes to its line.
    local function ShowWhy(onSwitch)
        Labels()
        local spec, from, choice, have
        local level = who and who.level or tonumber(UnitLevel and UnitLevel("player")) or 1
        if who then spec, from, have = who.spec, who.specFrom, who.have
        elseif ns.MySpec then
            spec, from = ns.MySpec()
            choice, have = ns.PathChoice(), ns.StatsNow(spec)
        end
        if who and from then from = from:gsub("your", "their") end
        local sheet, guide = ns.StatSheet(spec)
        local rows = {}
        if sheet then
            summary:SetText(("%s, as %s%s|r"):format(who and ("What " .. who.name .. " should look for") or "What to look for on gear", GOLD, ns.SpecWords(spec)))
            sub:SetText(("Going by %s."):format(from or "their talents"))
            for _, group in ipairs(sheet) do rows[#rows + 1] = { group = group } end
            -- The goals are for raid bosses: nothing to think about before 60.
            local goals = {}
            for _, stat in ipairs(level >= 60 and guide or {}) do
                if stat.enough then goals[#goals + 1] = stat.word .. " " .. ns.StatHave(stat, have) end
            end
            if #goals > 0 then rows[#rows + 1] = { group = { label = "For raid bosses", words = table.concat(goals, ", ") } } end
            -- The TalentMate build and the points spent disagree: say so,
            -- and one press goes by the other. Last, so a second press of A
            -- never switches by accident.
            if choice then rows[#rows + 1] = { switch = choice } end
        else
            summary:SetText("What to look for")
            sub:SetText("")
        end
        list:SetItems(rows, who and ("Log in to %s once with AuctionMate on, so their talents are known."):format(who.name) or "The game hasn't said what your talents are yet. Try again in a moment.")
        for _, row in ipairs(list.rows) do if row.padPins then row.padPins.UP = nil end end
        local first = sheet and list.rows[1] or nil
        H.PadJump(first, "UP", whyButton)
        if whyButton.padPins then whyButton.padPins.DOWN = first end
        H.PadJump(whyButton, "DOWN", first)
        H.PadRefresh(onSwitch and choice and list.rows[#rows] or first or whyButton)
    end

    local function Show(result)
        -- For somebody chosen before, or while the list shows something else: not now.
        if result.who ~= (who and who.key or nil) or choosing or explaining then return end
        local waiting = result.waiting or 0
        if result ~= shown and waiting > 0 then
            stuck = lastWaiting and waiting >= lastWaiting and stuck + 1 or 0
            lastWaiting = waiting
        end
        -- The game can stop answering for minutes (28 Dec 2026), and a few
        -- items never load: after a while that gets no further, say what's
        -- known, and keep looking, less often.
        local more, slow = waiting > 0, stuck >= 24
        result.settled = not more or slow
        shown = result
        if H.Current() ~= "gear" or not list then return end
        Labels()
        local plan = result.plan
        local path = result.spec and ns.SpecWords(result.spec)
        local about = ("%s, level %d%s"):format(result.me and result.me.name or "you", result.level or 0,
            path and (", as " .. GOLD .. path .. "|r") or "")
        if plan and plan.open > 0 then
            summary:SetText(("Your SecondOpinion plan first, for %s"):format(about))
        else
            summary:SetText(("Best buy for each slot, for %s"):format(about))
        end
        local message, rows, buys, total
        if result.looked == 0 then
            message = "No auction prices yet: open the auction house a moment (a full read starts), or search for things."
            rows = {}
        else
            rows, buys, total = Rows(result)
        end
        local bits = {}
        if (buys or 0) > 0 and who then bits[1] = ("%d to buy, about %s"):format(buys, ns.ShortMoney(total))
        elseif (buys or 0) > 0 then bits[1] = ("%d to buy, about %s for %s"):format(buys, ns.MoneyText(total), buys == 1 and "it" or "all") end
        local state = ns.PriceState and ns.PriceState()
        if state and state.reading then bits[#bits + 1] = "reading prices now"
        else
            local ago = state and Ago(state.finished)
            if ago then bits[#bits + 1] = (who and "prices " or "prices read ") .. ago end
        end
        if who and who.seen and not more then bits[#bits + 1] = "gear seen " .. Ago(who.seen) end
        if more then bits[#bits + 1] = (slow and "waiting for the game: %d items to go" or "%d items still loading"):format(result.waiting) end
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
        if whyButton.padPins then whyButton.padPins.DOWN = first and list.rows[first] or nil end
        H.PadJump(whyButton, "DOWN", first and list.rows[first] or nil)
        if forButton.padPins then forButton.padPins.DOWN = modeButton end
        -- The cursor starts on the first item, unless you've been here a while.
        local now = GetTime and GetTime() or 0
        if opened and first then
            -- Or still where it was put when the page opened: the list can
            -- take a few seconds to fill.
            if now - opened < 1.5 or (now - opened < 15 and ns.PadHints.Current(H.Frame()) == modeButton) then H.PadRefresh(list.rows[first]) end
            opened = nil
        end
        -- The game is loading some items: look again while that gets
        -- anywhere (only those items are looked at again).
        if timer or not (C_Timer and C_Timer.After) then return end
        -- Or prices are being read: look again when they're in.
        if not more and not (state and state.reading) then return end
        timer = true
        C_Timer.After(slow and more and 10 or more and 1.5 or 3, function()
            timer = false
            if H.Current() ~= "gear" or not shown then return end
            if more then ns.ForgetUpgrades() end
            H.RefreshGear()
        end)
    end

    function H.RefreshGear()
        if H.Current() ~= "gear" or not list then return end
        if choosing then ShowChoice() return end
        if explaining then return end
        if not shown then
            summary:SetText(("Looking for upgrades for %s..."):format(who and who.name or "you"))
            sub:SetText("")
            list:SetItems({}, "Looking through the prices...")
        end
        ns.FindUpgrades(function(result) ns.Try("ShowUpgrades", Show, result) end, true, who)
    end

    local function Fresh() shown, lastWaiting, stuck, undo = nil, nil, 0, nil end
    local function Choose(char)
        if not char.me and not char.gear then
            H.Say(("Log in to %s once first, so their gear is known."):format(char.name), true)
            return
        end
        choosing, who = false, not char.me and char or nil
        Fresh()
        opened = GetTime and GetTime() or 0
        Labels()
        H.PadRefresh(modeButton)
        H.RefreshGear()
    end
    local function StopChoosing()
        choosing = false
        Fresh()
        Labels()
        H.PadRefresh(forButton)
        H.RefreshGear()
    end

    -- By the points spent instead of the TalentMate build, or back.
    local function Switch(choice)
        local on = not choice.bySpent
        if not ns.GoBySpent(on) then H.Say("Couldn't switch: try again in a moment.", true) return end
        ns.Try("RecordCharacter", ns.RecordCharacter)
        ns.ForgetUpgrades(true)
        Fresh()
        ShowWhy(true)
        H.Say(("Upgrades now go by %s: %s."):format(on and "the points you've spent" or "your TalentMate build", ns.SpecWords(on and choice.spent or choice.build)))
    end

    -- Back to the upgrades, as they were.
    local function StopWhy()
        explaining = false
        Labels()
        if shown then Show(shown) else H.RefreshGear() end
        H.PadRefresh(whyButton)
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
            ns.ForgetSpec(); ns.ForgetUpgrades(true); Fresh(); H.RefreshGear()
        end, "go")
        forButton = H.Button(parent, "For: you", 150, function()
            if choosing then StopChoosing() return end
            choosing = true
            ShowChoice()
        end)
        forButton:SetPoint("RIGHT", againButton, "LEFT", -8, 0)
        H.PadGlyph(againButton, 1)
        againButton:SetPoint("TOPRIGHT", 0, 0)
        summary:SetPoint("RIGHT", forButton, "LEFT", -10, 0)
        sub:SetPoint("RIGHT", forButton, "LEFT", -10, 0)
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
        whyButton = H.Button(parent, "What to look for", 160, function()
            if explaining then StopWhy() return end
            explaining = true
            ShowWhy()
        end)
        list = H.List(parent, {
            icon = true, nameTitle = "Item (press to find it on the Buy tab)",
            columns = {
                { key = "change", title = "What it changes", width = 330 },
                { key = "wear", title = "Wear", width = 70 },
                { key = "price", title = "Price", width = 130 },
            },
            fill = function(row, item)
                if item.switch then
                    local choice = item.switch
                    row.icon:Hide()
                    row.name:ClearAllPoints()
                    row.name:SetPoint("LEFT", 8, 0)
                    row.name:SetPoint("RIGHT", row, "RIGHT", -148, 0)
                    row.name:SetText((choice.bySpent and "Your TalentMate build is %s%s|r. Press to go by that instead."
                        or "Most of the points you've spent are in %s%s|r. Press to go by those instead."):format(GOLD, ns.SpecWords(choice.bySpent and choice.build or choice.spent)))
                    row.price:SetText(BLUE .. "switch|r")
                    return
                end
                if item.group then
                    local group = item.group
                    row.icon:Hide()
                    -- The words have the whole row.
                    row.name:ClearAllPoints()
                    row.name:SetPoint("LEFT", 8, 0)
                    row.name:SetPoint("RIGHT", row, "RIGHT", -8, 0)
                    row.name:SetText(("%s%s:|r  %s"):format(group.skip and GREY or GOLD, group.label, group.skip and GREY .. group.words .. "|r" or group.words))
                    return
                end
                if item.char then
                    local char = item.char
                    row.icon:Hide()
                    row.name:SetPoint("LEFT", 8, 0)
                    row.name:SetText(char.me and ("You (" .. char.name .. ")") or char.name)
                    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[char.classFile]
                    if color then row.name:SetTextColor(color.r, color.g, color.b) end
                    local path = char.spec and ns.SpecWords(char.spec)
                    row.change:SetText(("%slevel %d"):format(path and path .. ", " or "", char.level))
                    row.price:SetText(char.me and "now" or not char.gear and GREY .. "log in once|r" or Ago(char.seen) or "")
                    return
                end
                row.icon:SetTexture(item.icon or (C_Item and H.Call(C_Item.GetItemIconByID, item.id)))
                row.name:SetTextColor(H.QualityColor(item.quality or 1))
                if item.gift then
                    local state = ns.GiftState(item.gift)
                    row.name:SetText(("%s%s|r  %s"):format("|cffd9d9d9", item.word, item.name or ""))
                    row.change:SetText("|cff66ff66Yours for them already|r")
                    row.price:SetText(BLUE .. (state == "sent" and "mailed" or state == "bags" and "mail it" or "in your mail") .. "|r")
                    return
                end
                row.change:SetText(ns.CompareText(item.result, true))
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
                if item.group then StopWhy() return end
                if item.switch then Switch(item.switch) return end
                if item.char then Choose(item.char) return end
                if item.gift then
                    -- Changed your mind, or it never came: a second press.
                    local now = GetTime and GetTime() or 0
                    if undo == item.gift and now - undoAt < 6 then
                        undo = nil
                        ns.DropGift(item.gift)
                        Again()
                        H.Say("Looking for another.")
                        return
                    end
                    undo, undoAt = item.gift, now
                    local state = ns.GiftState(item.gift)
                    H.Say((state == "sent" and "Mailed to %s." or state == "bags" and "In your bags: mail it to %s." or "Collect it from your mail, for %s."):format(who.name)
                        .. " Press again to look for another.")
                    return
                end
                if item.best == "bag" and who then
                    ns.AddGift(who, item)
                    Again()
                    H.Say(("Set aside for %s. At a mailbox: %s."):format(who.name, type(MailMateDB) == "table" and "MailMate's Quick send" or "mail it to them"))
                    return
                end
                if item.best == "bag" then
                    H.Say("Yours: equip it from your bags.")
                    return
                end
                local plain = C_Item and C_Item.GetItemInfo and H.Call(C_Item.GetItemInfo, item.id) or nil
                H.SearchFor(item.name, item.id, type(plain) == "string" and plain or nil,
                    { key = item.key, price = item.listed and item.price or nil,
                        gift = who and { char = who, id = item.id, name = item.name, slot = item.slot } or nil })
            end,
            tip = function(item, row)
                if item.switch or (item.group and not item.group.stats) then return end
                if item.group then
                    H.Tip(row, function(tip)
                        -- On the strip the row itself is the heading.
                        if not tip.First then tip:SetText(item.group.label) end
                        for _, stat in ipairs(item.group.stats) do tip:AddLine(GOLD .. stat.word .. "|r: " .. stat.does, 1, 1, 1, true) end
                    end)
                    return
                end
                if item.char then
                    H.Tip(row, function(tip)
                        local char = item.char
                        tip:SetText(char.name)
                        if char.me then tip:AddLine("The character you're on.", 0.85, 0.85, 0.85, true)
                        elseif char.gear then tip:AddLine("What's for sale is judged by the gear they wore then. Anything you buy here is kept as theirs, ready to mail.", 0.85, 0.85, 0.85, true)
                        else tip:AddLine("Log in to them once with AuctionMate on, so their gear is known.", 1, 0.82, 0.3, true) end
                    end)
                    return
                end
                H.Tip(row, function(tip)
                    -- Why it's here: first on the strip, under the item on a tooltip.
                    local Why = tip.First or tip.AddLine
                    H.rowTip = not item.gift
                    pcall(function() if item.link and item.link:find("|H", 1, true) then tip:SetHyperlink(item.link) else tip:SetItemByID(item.id) end end)
                    H.rowTip = nil
                    tip:AddLine(" ")
                    if item.gift then
                        Why(tip, ("For %s already. Press twice to look for another."):format(item.gift.toName or "them"), 0.4, 0.8, 1, true)
                        return
                    end
                    -- First of all: is it good for them, and what does it cost them?
                    do
                        local result = item.result
                        local path = result.spec and ns.SpecWords(result.spec)
                        local gives, takes = ns.GainLoss(result, result.spec)
                        local instead = result.instead and not result.empty and result.instead
                        if gives then
                            Why(tip, ("%s%s:|r %s"):format("|cff66ff66", path and ("Good for " .. path) or "It gives", gives), 1, 1, 1, true)
                        end
                        if takes then Why(tip, ("%s%s:|r %s"):format("|cffff9040", who and "They give up" or "You give up", takes), 1, 1, 1, true)
                        elseif result.empty then Why(tip, "Nothing worn there now.", 0.7, 0.7, 0.7, true)
                        elseif result.minor then
                            local minor = result.minor
                            Why(tip, ("%s, but little use here: %s"):format(who and "They lose" or "You lose", table.concat(minor, ", ", 1, math.min(3, #minor))
                                .. (#minor > 3 and (" and %d more"):format(#minor - 3) or "")), 0.7, 0.7, 0.7, true)
                        elseif gives then Why(tip, "Nothing given up.", 0.7, 0.7, 0.7, true) end
                        if instead then Why(tip, "Instead of " .. instead, 0.7, 0.7, 0.7, true) end
                        -- What it costs once it has been sold again.
                        local real, back = nil, nil
                        if item.best ~= "bag" then real, back = ns.RealCost(item) end
                        if real and real > 0 then
                            Why(tip, ("%sReal cost %s:|r a vendor pays %s when you sell it later."):format(GOLD, ns.MoneyText(real), ns.MoneyText(back)), 1, 1, 1, true)
                        elseif real then
                            Why(tip, ("%sCosts nothing in the end:|r a vendor pays %s when you sell it later."):format("|cff66ff66", ns.MoneyText(back)), 1, 1, 1, true)
                        end
                    end
                    -- SecondOpinion 0.10.0+ adds its reason to every item tooltip.
                    if item.goal and type(SecondOpinion_PlanMatch) ~= "function" then
                        for index, line in ipairs(ns.UpgradeReason(item) or {}) do
                            -- What it gives is said above.
                            if not (line:find("^Good for ") or line:find("^Adds ") or line:find("^Fills an empty")) then Why(tip, line, index == 1 and 0.4 or 0.85, index == 1 and 0.8 or 0.85, index == 1 and 1 or 0.85, true) end
                        end
                    end
                    if item.best == "bag" and who then Why(tip, ("In your bags already, and as good as anything for sale. Press to set it aside for %s."):format(who.name), 0.4, 0.8, 1, true)
                    elseif item.best == "bag" then Why(tip, "As good as anything you could buy, and yours already: equip it.", 0.4, 0.8, 1, true)
                    elseif item.best == "over" then Why(tip, "The cheapest upgrade for this slot, over your limit. Press More to raise it.", 1, 0.56, 0.25, true)
                    elseif item.top then
                        Why(tip, (item.price < item.top.price and "Nearly as good as the biggest upgrade, %s (%s), for less."
                            or "Nearly as good as the biggest upgrade, %s (%s), and costs less in the end."):format(item.top.name, ns.MoneyText(item.top.price)), 0.4, 1, 0.4, true)
                    end
                    if item.met then Why(tip, "You meet your plan's goal for this slot; this would beat what you wear.", 0.4, 0.8, 1, true) end
                    if not item.best and Owned(item.id) then Why(tip, "You have one in your bags: equip it to meet this goal.", 0.4, 0.8, 1, true) end
                    if item.soon then Why(tip, (who and "Nothing better for now. They can wear this at level %d." or "Nothing better for now. Buy this, wear it at level %d."):format(item.from), 1, 0.82, 0.3, true) end
                    if item.soon and item.dear then Why(tip, "Over your limit. Press More to raise it.", 1, 0.56, 0.25, true) end
                    if who and item.slot >= 16 and item.slot <= 18 then tip:AddLine("Check that they have trained this kind of weapon.", 0.8, 0.8, 0.8, true) end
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
            whyButton:ClearAllPoints(); whyButton:SetPoint("RIGHT", modeButton, "LEFT", -8, 0)
            list.frame:SetPoint("TOPLEFT", 0, top - M.button - 8)
            list.frame:SetPoint("BOTTOMRIGHT", 0, 0)
        end)
        -- The buttons in a row, left to right, with the D-pad.
        H.PadJump(lessButton, "RIGHT", moreButton)
        H.PadJump(moreButton, "LEFT", lessButton)
        H.PadJump(moreButton, "RIGHT", whyButton)
        H.PadJump(whyButton, "LEFT", moreButton)
        H.PadJump(whyButton, "RIGHT", modeButton)
        H.PadJump(whyButton, "UP", forButton)
        H.PadJump(modeButton, "LEFT", whyButton)
        H.PadJump(modeButton, "UP", againButton)
        H.PadJump(againButton, "DOWN", modeButton)
        H.PadJump(againButton, "LEFT", forButton)
        H.PadJump(forButton, "RIGHT", againButton)
        H.PadJump(forButton, "DOWN", modeButton)
        H.PadJump(moreButton, "UP", forButton)
    end
    -- For a new player (PadHints.lua).
    H.AddTips("gear", {
        { id = "gear-for", text = "Press this to shop for another of your characters.", at = function() return forButton end,
            when = function() return forButton:IsShown() end },
        { id = "gear-max", text = "Less and More set the most you would spend on one item.", at = function() return moreButton end },
        { id = "gear-find", text = "Choose an item to find it on the Buy tab. Nothing is bought until you press Buy there.", at = function() return list.frame end },
    })

    function view.show()
        Fresh()
        choosing, explaining = false, false
        -- As they are now (removed since, say: back to you).
        local key = who and who.key
        who = nil
        for _, char in ipairs(key and ns.MyCharacters() or {}) do if char.key == key and char.gear and not char.me then who = char end end
        opened = GetTime and GetTime() or 0
        ns.ForgetSpec()
        Labels()
        H.RefreshGear()
    end
    function view.target() return modeButton end
    -- What A and B do, for the hints: A on the cheat sheet only goes back,
    -- so that's said once, for B.
    function view.does(item)
        local back = explaining and "Back to upgrades" or nil
        if not item or item.head then return nil, back end
        if item.group then return back, back end
        if item.switch then return "Switch", back end
        if item.char then return item.char.me and "Shop for you" or "Shop for them", nil end
        if item.gift then return "Look for another", nil end
        if item.best == "bag" then return who and "Set aside" or nil, nil end
        return "Find it on Buy", nil
    end
    function view.back()
        if choosing then StopChoosing(); return true end
        if explaining then StopWhy(); return true end
    end
    -- The next visit starts with you.
    function view.hide() who, choosing, explaining = nil, false, false end
    local target = H.View("gear")
    for key, value in pairs(view) do target[key] = value end
end
