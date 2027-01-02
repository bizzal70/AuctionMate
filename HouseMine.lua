local _, ns = ...

-- The My auctions and Shopping lists tabs. Both work from what Mine.lua and
-- Shopping.lua already know; only the showing is new.

local H = ns.H

----------------------------------------------------------------------------
-- My auctions
----------------------------------------------------------------------------

do
    local view = {}
    H.AddView("mine", nil)
    local list, summary, cancelButton, checkButton, detail
    local chosenID

    local function Chosen()
        for _, auction in ipairs(ns.Auctions()) do if auction.auctionID == chosenID then return auction end end
    end

    local ORDER = { undercut = 1, unknown = 2, checking = 2, sold = 3, lowest = 4, alone = 4 }
    local function Sorted()
        local sorted = {}
        for index, auction in ipairs(ns.Auctions()) do sorted[index] = auction end
        table.sort(sorted, function(a, b)
            local stateA, stateB = ORDER[ns.AuctionState(a)] or 5, ORDER[ns.AuctionState(b)] or 5
            if stateA ~= stateB then return stateA < stateB end
            if a.name ~= b.name then return a.name < b.name end
            return (a.auctionID or 0) < (b.auctionID or 0)
        end)
        return sorted
    end

    function H.RefreshMine()
        if H.Current() ~= "mine" or not list then return end
        local sorted = Sorted()
        local loading = #sorted == 0 and not ns.OwnedKnown()
        list:SetItems(sorted, loading and "Loading your auctions..." or "You have nothing up for auction.", true)
        local undercut, unchecked, checking, worth, sold = 0, 0, 0, 0, 0
        for _, auction in ipairs(sorted) do
            local state = ns.AuctionState(auction)
            if state == "undercut" then undercut = undercut + 1
            elseif state == "checking" then checking = checking + 1
            elseif state == "unknown" then unchecked = unchecked + 1
            elseif state == "sold" then sold = sold + 1 end
            if state ~= "sold" then worth = worth + (auction.price or 0) * auction.quantity end
        end
        local parts = { ("%d up, worth %s if it all sells"):format(#sorted - sold, ns.MoneyText(worth)) }
        if sold > 0 then parts[#parts + 1] = ("|cff50d050%d sold|r"):format(sold) end
        if checking > 0 then parts[#parts + 1] = ("checking, %d to go"):format(checking)
        elseif undercut > 0 then parts[#parts + 1] = ("|cffff6060%d undercut|r"):format(undercut)
        elseif unchecked == 0 and #sorted > sold then parts[#parts + 1] = "|cff50d050none undercut|r"
        elseif unchecked > 0 then parts[#parts + 1] = "press Check to see which are undercut" end
        summary:SetText(loading and "" or table.concat(parts, "   "))
        local auction = Chosen()
        cancelButton:Allow(auction ~= nil and not auction.sold)
        if auction and H.Armed(cancelButton, auction.auctionID) then
            local cost = ns.CancelCost(auction)
            cancelButton:SetLabel(cost and cost > 0 and ("Sure? Costs " .. ns.MoneyText(cost)) or "Sure? Press again")
        else
            cancelButton:SetLabel("Cancel this auction")
        end
        detail:SetText(auction and auction.name or "Choose an auction to cancel it.")
    end

    function view.build(_, parent)
        summary = H.Text(parent, "GameFontHighlight")
        summary:SetPoint("LEFT", parent, "TOPLEFT", 4, -14)
        checkButton = H.Button(parent, "Check for undercuts", 170, function() ns.CheckAuctions(); H.RefreshMine() end, "go")
        H.PadGlyph(checkButton, 1)
        checkButton:SetPoint("TOPRIGHT", 0, 0)
        H.PadWide(checkButton)
        list = H.List(parent, {
            icon = true, nameTitle = "Item",
            columns = {
                { key = "count", title = "How many", width = 86 },
                { key = "price", title = "Yours, each", width = 150 },
                { key = "state", title = "Against others", width = 190 },
            },
            fill = function(row, auction)
                row.icon:SetTexture(C_Item and H.Call(C_Item.GetItemIconByID, auction.itemID))
                row.name:SetText(auction.name)
                row.count:SetText(tostring(auction.quantity))
                row.price:SetText(auction.price and ns.MoneyText(auction.price) or "bids only")
                local state, by = ns.AuctionState(auction)
                row.state:SetText(state == "undercut" and ("|cffff6060under by " .. ns.MoneyText(by) .. "|r")
                    or ({ sold = "|cff50d050sold|r", checking = "|cff999999checking...|r", lowest = "|cff50d050lowest|r",
                        alone = "|cff50d050only one up|r", unknown = "|cff999999not checked|r" })[state] or "")
            end,
            chosen = function(auction) return auction.auctionID == chosenID end,
            click = function(auction)
                chosenID = auction.auctionID
                H.Disarm()
                H.RefreshMine()
                H.PadRefresh(cancelButton)
            end,
            tip = function(auction, row) H.Tip(row, function(tip) tip:SetItemByID(auction.itemID) end) end,
        })
        detail = H.Text(parent, "GameFontHighlight")
        cancelButton = H.Button(parent, "Cancel this auction", 190, function()
            local auction = Chosen()
            if not auction then return end
            local cost = ns.CancelCost(auction)
            if H.Arm(cancelButton, auction.auctionID, cost and cost > 0 and ("Sure? Costs " .. ns.MoneyText(cost)) or "Sure? Press again", H.RefreshMine) then
                if pcall(C_AuctionHouse.CancelAuction, auction.auctionID) then
                    H.Say(("Canceled your %s; it comes back in the mail."):format(auction.name))
                    chosenID = nil
                else
                    H.Say("The game didn't cancel it.", true)
                end
                H.RefreshMine()
            end
        end)
        cancelButton:SetPoint("BOTTOMRIGHT", 0, 0)
        detail:SetPoint("LEFT", parent, "BOTTOMLEFT", 4, 14)
        detail:SetPoint("RIGHT", cancelButton, "LEFT", -10, 0)
        H.OnLayout(function(M)
            list.frame:SetPoint("TOPLEFT", 0, -(M.button + 8))
            list.frame:SetPoint("BOTTOMRIGHT", 0, M.button + 8)
        end)
    end
    -- For a new player (PadHints.lua).
    H.AddTips("mine", {
        { id = "mine-check", text = "{Y} looks whether anyone is selling the same for less than you.",
            mouse = "This looks whether anyone is selling the same for less than you.", at = function() return checkButton end },
        { id = "mine-cancel", text = "To take an auction down, choose it. It says what that costs, and asks twice.", at = function() return list.frame end },
    })

    function view.show()
        -- Not for a tab only passed through: the game drops questions asked too fast.
        if C_Timer and C_Timer.After then
            C_Timer.After(0.3, function() if H.Current() == "mine" then ns.AskOwned() end end)
        else
            ns.AskOwned()
        end
        ns.ReadOwned()
        H.RefreshMine()
        H.PadJump(list.rows[1], "UP", checkButton)
    end
    function view.target() return checkButton end
    function view.back()
        if chosenID then chosenID = nil; H.RefreshMine(); return true end
    end
    function view.tick() ns.PumpChecks() end
    local target = H.View("mine")
    for key, value in pairs(view) do target[key] = value end
end

----------------------------------------------------------------------------
-- Shopping lists
----------------------------------------------------------------------------

do
    local view = {}
    H.AddView("lists", nil)
    local list, side, nameText, totalText, prev, nextButton, deleteButton, addBox, addButton, newBox, newButton
    local chosenName, wantText, lessButton, moreButton, searchButton, removeButton
    local chosen

    local function Stand(item)
        local current = ns.CurrentList()
        for index, other in ipairs(current and current.items or {}) do if other == item then return index end end
    end

    function H.RefreshLists()
        if H.Current() ~= "lists" or not list then return end
        local current, index = ns.CurrentList()
        local count = type(ns.db.lists) == "table" and #ns.db.lists or 0
        if chosen and not Stand(chosen) then chosen = nil end
        nameText:SetText(current and (count > 1 and ("%s  |cff999999(%d of %d)|r"):format(current.name, index, count) or current.name) or "No lists yet")
        prev:SetShown(count > 1)
        nextButton:SetShown(count > 1)
        prev:Allow((index or 1) > 1)
        nextButton:Allow((index or 1) < count)
        deleteButton:SetShown(current ~= nil)
        deleteButton:SetLabel(current and H.Armed(deleteButton, current) and "Sure? Delete" or "Delete list")
        list:SetItems(current and current.items or {}, current and "This list is empty.\n\nAdd something with the box below."
            or "Add something with the box below and a list is made for it.\n\nOr on Buy, open an item and press Add to shopping list. What's still to buy shows when Buy opens.", true)
        local total, unpriced, needed = 0, 0, 0
        for _, item in ipairs(current and current.items or {}) do
            local need, cost = ns.StillNeeded(item)
            if need > 0 then
                needed = needed + 1
                if cost then total = total + cost else unpriced = unpriced + 1 end
            end
        end
        totalText:SetText(needed > 0 and ("Still to buy: %d, about %s%s"):format(needed, ns.MoneyText(total),
            unpriced > 0 and (" (%d without a price)"):format(unpriced) or "") or "")
        local on = chosen ~= nil
        for _, part in ipairs({ lessButton, moreButton, searchButton, removeButton }) do part:SetShown(on); part:Allow(on) end
        chosenName:SetText(on and chosen.name or (current and #current.items > 0 and "Choose something on the list." or ""))
        local banked = on and ns.HaveInBank(chosen) or 0
        wantText:SetText(on and (("Want %d, have %d"):format(chosen.want, ns.HaveCount(chosen)) .. (banked > 0 and (" (%d in bank)"):format(banked) or "")) or "")
    end

    function view.build(_, parent)
        prev = H.Button(parent, "<", 34, function() ns.db.listIndex = math.max(1, (ns.db.listIndex or 1) - 1); H.RefreshLists() end)
        prev:SetPoint("TOPLEFT", 0, 0)
        nextButton = H.Button(parent, ">", 34, function() ns.db.listIndex = math.min(#ns.db.lists, (ns.db.listIndex or 1) + 1); H.RefreshLists() end)
        nextButton:SetPoint("LEFT", prev, "RIGHT", 4, 0)
        nameText = H.Text(parent, "GameFontNormalLarge")
        nameText:SetPoint("LEFT", nextButton, "RIGHT", 10, 0)
        totalText = H.Text(parent, "GameFontHighlight", "RIGHT")
        totalText:SetPoint("TOPRIGHT", -4, -6)

        list = H.List(parent, {
            icon = true, nameTitle = "Item",
            columns = { { key = "have", title = "Have", width = 70 }, { key = "cost", title = "Still costs", width = 150 } },
            fill = function(row, item)
                local need, cost = ns.StillNeeded(item)
                row.icon:SetTexture(item.id and C_Item and H.Call(C_Item.GetItemIconByID, item.id))
                row.name:SetText(item.name)
                if need == 0 then row.name:SetTextColor(0.5, 0.8, 0.5) end
                row.have:SetText(("%d/%d"):format(math.min(item.want, ns.HaveCount(item)), item.want))
                row.cost:SetText(need == 0 and "|cff50d050got it|r" or (cost and ns.MoneyText(cost) or "|cff808080no price|r"))
            end,
            chosen = function(item) return item == chosen end,
            click = function(item)
                chosen = item
                H.RefreshLists()
                H.PadRefresh(searchButton)
            end,
            tip = function(item, row) if item.id then H.Tip(row, function(tip) tip:SetItemByID(item.id) end) end end,
        })

        side = H.Panel(parent)
        chosenName = H.Text(side, "GameFontNormalLarge", "CENTER")
        chosenName:SetPoint("TOPLEFT", 10, -14)
        chosenName:SetPoint("TOPRIGHT", -10, -14)
        wantText = H.Text(side, "GameFontHighlight", "CENTER")
        wantText:SetPoint("TOPLEFT", 10, -54)
        wantText:SetPoint("TOPRIGHT", -10, -54)
        lessButton = H.Button(side, "Want fewer", 110, function() if chosen then chosen.want = math.max(1, chosen.want - 1); H.RefreshLists() end end)
        moreButton = H.Button(side, "Want more", 110, function() if chosen then chosen.want = chosen.want + 1; H.RefreshLists() end end)
        searchButton = H.Button(side, "Find it", 226, function() if chosen then H.SearchFor(chosen.name, chosen.id) end end, "go")
        H.PadGlyph(searchButton, 1)
        searchButton.tall, searchButton.fixed = true, true
        removeButton = H.Button(side, "Take off the list", 226, function()
            if chosen then ns.RemoveFromList(ns.CurrentList(), Stand(chosen)); chosen = nil; H.RefreshLists(); H.PadRefresh(list.rows[1]) end
        end)
        deleteButton = H.Button(side, "Delete list", 226, function()
            local current, index = ns.CurrentList()
            if current and H.Arm(deleteButton, current, "Sure? Delete", H.RefreshLists) then
                table.remove(ns.db.lists, index)
                ns.db.listIndex = math.max(1, index - 1)
                H.Say("Deleted the list " .. current.name .. ".")
                H.RefreshLists()
            end
        end)

        addBox = H.Box(parent, 250)
        ns.Hint(addBox, H.PadUI() and "Item name" or "Item name, or shift-click one")
        addBox.hint:SetPoint("LEFT", 8, 0)
        local function Add()
            local id, name = ns.ParseItem(addBox:GetText())
            if name then
                local item, where = ns.AddToList(nil, id, name, 1)
                H.Say(("%s is on %s (%d wanted)."):format(item.name, where.name, item.want))
                addBox:SetText("")
            end
            addBox:ClearFocus()
            H.RefreshLists()
        end
        addBox:SetScript("OnEnterPressed", Add)
        addButton = H.Button(parent, "Add", 60, Add)
        newBox = H.Box(parent, 180)
        ns.Hint(newBox, "New list's name")
        newBox.hint:SetPoint("LEFT", 8, 0)
        local function New()
            local made = ns.NewList(newBox:GetText())
            newBox:SetText("")
            newBox:ClearFocus()
            H.Say("Made the list " .. made.name .. ".")
            H.RefreshLists()
        end
        newBox:SetScript("OnEnterPressed", New)
        newButton = H.Button(parent, "New list", 90, New)
        addBox:SetPoint("BOTTOMLEFT", 0, 0)
        addButton:SetPoint("LEFT", addBox, "RIGHT", 6, 0)
        newBox:SetPoint("LEFT", addButton, "RIGHT", 18, 0)
        newButton:SetPoint("LEFT", newBox, "RIGHT", 6, 0)

        H.OnLayout(function(M)
            local edge = M.button + 8
            list.frame:SetPoint("TOPLEFT", 0, -edge)
            list.frame:SetPoint("BOTTOMRIGHT", -262, edge)
            side:SetPoint("TOPLEFT", list.frame, "TOPRIGHT", 8, 0)
            side:SetPoint("BOTTOMRIGHT", 0, edge)
            lessButton:SetPoint("TOPLEFT", 14, -80)
            moreButton:SetPoint("LEFT", lessButton, "RIGHT", 6, 0)
            searchButton:SetPoint("TOPLEFT", 14, -80 - edge)
            removeButton:SetPoint("TOPLEFT", 14, -80 - edge * 2 - 12)
            deleteButton:SetPoint("BOTTOMLEFT", 14, 12)
        end)
    end
    -- For a new player (PadHints.lua).
    H.AddTips("lists", {
        { id = "lists-add", text = "Keep a list of things to buy: type a name here and press Add. The Buy tab opens on what is still missing.", at = function() return addBox end },
        { id = "lists-find", text = "Choose something on your list and press {Y} to look for it.",
            mouse = "Choose something on your list, then press Find it.", at = function() return searchButton end, when = function() return searchButton:IsVisible() end },
    })

    function view.show() H.RefreshLists() end
    function view.target() 
        local row = list and list.rows[1]
        return row and row:IsVisible() and row or addButton
    end
    function view.back()
        if chosen then chosen = nil; H.RefreshLists(); return true end
    end
    local target = H.View("lists")
    for key, value in pairs(view) do target[key] = value end

    local function InsertLink(link)
        if addBox and addBox.HasFocus and addBox:HasFocus() and type(link) == "string" then addBox:SetText(link) end
    end
    if hooksecurefunc then
        if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
        if type(ChatFrameUtil) == "table" and ChatFrameUtil.InsertLink then pcall(hooksecurefunc, ChatFrameUtil, "InsertLink", InsertLink) end
    end

    local events = CreateFrame("Frame")
    pcall(events.RegisterEvent, events, "BAG_UPDATE_DELAYED")
    events:SetScript("OnEvent", function() if ns.db then ns.Try("RefreshLists", H.RefreshLists) end end)
end
