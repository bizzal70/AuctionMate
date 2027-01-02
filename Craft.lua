local addonName, ns = ...

-- Cost and profit beside the profession window: for the recipe you have
-- selected, what each reagent costs at the auction house, what the whole
-- craft costs, what the result sells for there (after the auction house's
-- 5% cut) and the profit. Prices are the usual prices AuctionMate knows
-- (Core.lua, ns.UsualPrice): its own 14-day history, else JunkMate's.
-- Reagents without a price are named, and the profit is left out rather
-- than guessed.

local AH_CUT = 0.05
local MAX_ROWS = 8
local WIDTH = 330       -- room for full names on a handheld's larger text

local current            -- recipe ID picked in the modern profession window

local function Usable(value) return ns.Usable(value) end
local function Number(value) return Usable(value) and type(value) == "number" and value or nil end
local function Text(value) return Usable(value) and type(value) == "string" and value ~= "" and value or nil end

-- Names the game hasn't loaded yet: asked for, and the panel fills them in
-- half a second later (see the watcher).
local namesWanted, asked = false, {}
local function ItemName(itemID)
    if C_Item and C_Item.GetItemNameByID then
        local ok, name = pcall(C_Item.GetItemNameByID, itemID)
        if ok and Text(name) then return name end
    end
    if C_Item and C_Item.GetItemInfo then
        local ok, name = pcall(C_Item.GetItemInfo, itemID)
        if ok and Text(name) then return name end
    end
    -- Not for ever: some item IDs never load.
    asked[itemID] = (asked[itemID] or 0) + 1
    if asked[itemID] <= 10 then namesWanted = true end
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
    return "item " .. itemID
end

-- The recipe as AuctionMate needs it: { name, out (item ID or nil),
-- made (average number made), reagents = { { id, n } } }.
function ns.ModernRecipe(recipeID)
    local api = C_TradeSkillUI
    if not (api and api.GetRecipeSchematic and recipeID) then return nil end
    local ok, schematic = pcall(api.GetRecipeSchematic, recipeID, false)
    if not ok or type(schematic) ~= "table" then return nil end
    local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
    local recipe = { name = Text(schematic.name), out = Number(schematic.outputItemID), reagents = {} }
    local low, high = Number(schematic.quantityMin) or 1, Number(schematic.quantityMax) or Number(schematic.quantityMin) or 1
    recipe.made = (low + high) / 2
    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        local first = type(slot.reagents) == "table" and slot.reagents[1]
        local itemID = first and Number(first.itemID)
        local count = Number(slot.quantityRequired)
        local needed = slot.required ~= false and (basic == nil or slot.reagentType == nil or slot.reagentType == basic)
        if itemID and count and count > 0 and needed then
            recipe.reagents[#recipe.reagents + 1] = { id = itemID, n = count }
        end
    end
    if #recipe.reagents == 0 then return nil end
    return recipe
end

-- The older profession window, by the selected line.
function ns.ClassicRecipe()
    if not (GetTradeSkillSelectionIndex and GetTradeSkillNumReagents) then return nil end
    local ok, index = pcall(GetTradeSkillSelectionIndex)
    index = ok and Number(index)
    if not index or index < 1 then return nil end
    local recipe = { reagents = {} }
    local okName, name = pcall(GetTradeSkillInfo, index)
    recipe.name = okName and Text(name) or nil
    local okLink, link = pcall(GetTradeSkillItemLink, index)
    link = okLink and Text(link)
    recipe.out = link and tonumber(link:match("item:(%d+)")) or nil
    local okMade, low, high = pcall(GetTradeSkillNumMade, index)
    low, high = okMade and Number(low) or 1, okMade and Number(high) or nil
    recipe.made = (low + (high or low)) / 2
    local okCount, count = pcall(GetTradeSkillNumReagents, index)
    for i = 1, (okCount and Number(count) or 0) do
        local okInfo, _, _, needed = pcall(GetTradeSkillReagentInfo, index, i)
        local okReagent, reagentLink = pcall(GetTradeSkillReagentItemLink, index, i)
        reagentLink = okReagent and Text(reagentLink)
        local id = reagentLink and tonumber(reagentLink:match("item:(%d+)"))
        if okInfo and id and Number(needed) then recipe.reagents[#recipe.reagents + 1] = { id = id, n = needed } end
    end
    if #recipe.reagents == 0 then return nil end
    return recipe
end

-- The recipe picked right now, in whichever window the game shows.
function ns.SelectedRecipe()
    -- CraftingMate's window, standing in for the game's: its recipe.
    local mate = type(CraftingMate_Recipe) == "function" and select(2, pcall(CraftingMate_Recipe))
    if Number(mate) then current = mate end
    local form = not Number(mate) and ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    if form and form.GetRecipeInfo then
        local ok, info = pcall(form.GetRecipeInfo, form)
        if ok and type(info) == "table" and Number(info.recipeID) then current = info.recipeID end
    end
    if current then
        local recipe = ns.ModernRecipe(current)
        if recipe then return recipe end
    end
    return ns.ClassicRecipe()
end

-- What vendors sell for money without running out (Refreshing Spring Water):
-- learned whenever you open a shop, the price of one in copper. The auction
-- house isn't the place to buy those.
function ns.NoteVendor()
    if not (ns.db and GetMerchantNumItems and GetMerchantItemID and C_MerchantFrame and C_MerchantFrame.GetItemInfo) then return end
    ns.db.vendorSells = type(ns.db.vendorSells) == "table" and ns.db.vendorSells or {}
    local okCount, count = pcall(GetMerchantNumItems)
    for index = 1, okCount and Number(count) or 0 do
        local okID, itemID = pcall(GetMerchantItemID, index)
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, index)
        if okID and Number(itemID) and ok and type(info) == "table" then
            local price, stack, left = Number(info.price), Number(info.stackCount) or 1, Number(info.numAvailable)
            if price and price > 0 and left == -1 and not info.hasExtendedCost then
                ns.db.vendorSells[itemID] = price / math.max(1, stack)
            end
        end
    end
end
function ns.VendorSells(itemID)
    local known = ns.db and type(ns.db.vendorSells) == "table" and ns.db.vendorSells[itemID]
    return type(known) == "number" and known or nil
end
do
    local shop = CreateFrame("Frame")
    pcall(shop.RegisterEvent, shop, "MERCHANT_SHOW")
    pcall(shop.RegisterEvent, shop, "MERCHANT_UPDATE")
    shop:SetScript("OnEvent", function() ns.Try("NoteVendor", ns.NoteVendor) end)
end

-- The figures for a recipe: rows = { { name, n, each, total } }, cost (of
-- the priced reagents), missing (names without a price), each (the
-- result's price), sells (the result after the cut, for all made) and
-- profit (only when everything has a price).
function ns.CraftNumbers(recipe)
    local result = { rows = {}, cost = 0, missing = {} }
    for _, reagent in ipairs(recipe.reagents) do
        local vendor = ns.VendorSells(reagent.id)
        local each = vendor or ns.UsualPrice(reagent.id)
        local name = ItemName(reagent.id)
        local row = { name = name, vendor = vendor and true or nil, n = reagent.n, each = each, total = each and each * reagent.n or nil }
        result.rows[#result.rows + 1] = row
        if each then result.cost = result.cost + row.total else result.missing[#result.missing + 1] = name end
    end
    if recipe.out then
        result.each = ns.UsualPrice(recipe.out)
        if result.each then result.sells = result.each * (recipe.made or 1) * (1 - AH_CUT) end
    end
    if result.sells and #result.missing == 0 then result.profit = result.sells - result.cost end
    return result
end

----------------------------------------------------------------------------
-- Who can make it: your characters holding the reagents (bags, bank and
-- mail waiting for them), from AltGlance, which knows them all and keeps
-- to this character's realm and faction. Without AltGlance, just you.
----------------------------------------------------------------------------

local MAX_CHARS = 5

local function LiveCount(itemID)
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    if type(get) ~= "function" then return 0 end
    local ok, count = pcall(get, itemID, true)
    return ok and Number(count) or 0
end

-- { chars = { { name, classFile, me, have = { [itemID] = n }, crafts } },
--   together = crafts with everything in one place, altGlance = bool }
function ns.CraftSupply(recipe)
    local byKey, order = {}, {}
    local useAlts = type(AltGlance_Holders) == "function"
    local function Char(key, name, classFile, me)
        local char = byKey[key]
        if not char then
            char = { name = name, classFile = classFile, me = me, have = {} }
            byKey[key] = char
            order[#order + 1] = char
        end
        return char
    end
    local okName, myName = pcall(UnitName, "player")
    local okClass, _, myClass = pcall(UnitClass, "player")
    local you = Char("you", okName and Text(myName) or "You", okClass and myClass or nil, true)
    for _, reagent in ipairs(recipe.reagents) do
        local holders = useAlts and AltGlance_Holders(reagent.id) or nil
        local mineMail = 0
        for _, holder in ipairs(holders or {}) do
            if holder.me then
                -- Your own name stays your own: AltGlance's name for you
                -- (its full "Benno Oakhill" when a name is shared) made the
                -- line read "Benno (you)" or "Benno Oakhill (you)"
                -- depending on whether AltGlance listed you as a holder.
                mineMail = holder.mail or 0
            else
                local char = Char(holder.key or holder.name, holder.name, holder.classFile, false)
                char.have[reagent.id] = (char.have[reagent.id] or 0) + (holder.total or 0)
            end
        end
        -- You: what's in your bags and bank right now, plus mail waiting.
        you.have[reagent.id] = LiveCount(reagent.id) + mineMail
    end
    local pooled = {}
    for _, char in ipairs(order) do
        local crafts
        for _, reagent in ipairs(recipe.reagents) do
            local have = char.have[reagent.id] or 0
            pooled[reagent.id] = (pooled[reagent.id] or 0) + have
            local can = math.floor(have / reagent.n)
            crafts = crafts and math.min(crafts, can) or can
        end
        char.crafts = crafts or 0
    end
    local together
    for _, reagent in ipairs(recipe.reagents) do
        local can = math.floor((pooled[reagent.id] or 0) / reagent.n)
        together = together and math.min(together, can) or can
    end
    -- Who can make most first (you first among equals), then who holds most.
    local function Held(char) local n = 0 for _, v in pairs(char.have) do n = n + v end return n end
    table.sort(order, function(a, b)
        if a.crafts ~= b.crafts then return a.crafts > b.crafts end
        if a.me ~= b.me then return a.me end
        return Held(a) > Held(b)
    end)
    return { chars = order, together = together or 0, altGlance = useAlts }
end

----------------------------------------------------------------------------
-- The panel
----------------------------------------------------------------------------

local panel = CreateFrame("Frame", "AuctionMateCraftPanel", UIParent)
panel:SetSize(WIDTH, 100)
panel:SetFrameStrata("HIGH")
panel:SetClampedToScreen(true)
panel:Hide()
do
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.06, 0.96)
    ns.Outline(panel, 0.55)
end

local function Line(font, y)
    local left = panel:CreateFontString(nil, "OVERLAY", font)
    left:SetPoint("TOPLEFT", 10, y)
    left:SetPoint("RIGHT", -86, 0)
    left:SetJustifyH("LEFT")
    left:SetWordWrap(false)
    local right = panel:CreateFontString(nil, "OVERLAY", font)
    right:SetPoint("TOPRIGHT", -10, y)
    right:SetJustifyH("RIGHT")
    return { left = left, right = right }
end

panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
panel.title:SetPoint("TOPLEFT", 10, -10)
panel.title:SetPoint("TOPRIGHT", -10, -10)
panel.title:SetJustifyH("LEFT")
panel.title:SetWordWrap(false)
panel.rows = {}
local ROW = 17          -- line height: room to read on a handheld
for i = 1, MAX_ROWS do panel.rows[i] = Line("GameFontHighlightSmall", -14 - i * ROW) end
panel.cost = Line("GameFontHighlight", 0)
panel.who = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
panel.who:SetText("ON YOUR CHARACTERS")
panel.whoLines, panel.whoHave = {}, {}
for i = 1, MAX_CHARS do
    panel.whoLines[i] = Line("GameFontHighlightSmall", 0)
    local have = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    have:SetTextColor(0.78, 0.76, 0.70)
    have:SetJustifyH("LEFT")
    have:SetWordWrap(true)
    have:SetWidth(WIDTH - 30)
    panel.whoHave[i] = have
end
panel.together = Line("GameFontHighlightSmall", 0)
panel.sells = Line("GameFontHighlight", 0)
panel.profit = Line("GameFontHighlight", 0)
-- Puts the recipe's reagents (one craft's worth a press) on a shopping list.
panel.shop = CreateFrame("Button", nil, panel)
panel.shop:SetSize(WIDTH - 20, 24)
do
    local bg = panel.shop:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.08)
    local hover = panel.shop:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.12)
    panel.shop.label = panel.shop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.shop.label:SetPoint("CENTER")
    panel.shop.label:SetText("Buy these: add to shopping list")
end
panel.shop:SetScript("OnEnter", function(self)
    if not ns.PadHints.Own(self, "ANCHOR_RIGHT") then return end
    GameTooltip:AddLine(self.label:GetText())
    GameTooltip:AddLine("Puts what you're short of for one more craft on your shopping list (a press each). What you have enough of stays off. At the auction house the list shows what you want, what you have and what's left to buy. Things a vendor sells are named in chat instead, once you've opened that vendor's shop.", 1, 1, 1, true)
    GameTooltip:Show()
end)
panel.shop:SetScript("OnLeave", function() GameTooltip:Hide() end)
panel.shop:SetScript("OnClick", function() ns.AddRecipeToList(ns.SelectedRecipe()) end)

-- With AltGlance: plan this craft with this character as the crafter, so
-- your other characters are reminded what to send here (one craft a press).
panel.plan = CreateFrame("Button", nil, panel)
panel.plan:SetSize(WIDTH - 20, 24)
do
    local bg = panel.plan:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.08)
    local hover = panel.plan:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.12)
    panel.plan.label = panel.plan:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.plan.label:SetPoint("CENTER")
    panel.plan.label:SetText("Get these from my alts: plan it here")
end
panel.plan:SetScript("OnEnter", function(self)
    if not ns.PadHints.Own(self, "ANCHOR_RIGHT") then return end
    GameTooltip:AddLine("Get these from my alts: plan it here")
    GameTooltip:AddLine("Adds one of this craft to AltGlance's plan, with this character as the crafter. When you log in to your other characters, those holding the reagents are reminded to send them here.", 1, 1, 1, true)
    GameTooltip:Show()
end)
panel.plan:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- The profession being shown, for the plan ("Cooking").
local function ProfessionName()
    if C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo then
        local ok, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if ok and type(info) == "table" and Text(info.professionName) then return info.professionName end
    end
    if GetTradeSkillLine then
        local ok, name = pcall(GetTradeSkillLine)
        if ok and Text(name) then return name end
    end
    return ""
end

function ns.PlanRecipe(recipe)
    if not (recipe and type(AltGlance_PlanAdd) == "function") then return nil end
    local count = AltGlance_PlanAdd(ProfessionName(), { name = recipe.name, reagents = recipe.reagents }, 1)
    if count then
        ns.Print(("Planned %s x%d here. Your other characters holding the reagents are reminded to send them when you log in to them (AltGlance)."):format(recipe.name or "it", count))
        ns.CraftSaid(recipe, "plan", "Planned for your alts" .. (count > 1 and (" (x%d)"):format(count) or ""))
    else
        ns.CraftSaid(recipe, "plan", "AltGlance couldn't plan this one", true)
    end
    return count
end
panel.plan:SetScript("OnClick", function() ns.PlanRecipe(ns.SelectedRecipe()) end)

-- What a press did, in a few words under the buttons (chat, often behind
-- the window, has the details). It stays until another recipe is picked or
-- another button pressed; with no room below, it's on the button itself.
local done
function ns.CraftSaid(recipe, button, text, bad)
    done = recipe and recipe.name and { name = recipe.name, button = button, text = text, bad = bad or false } or nil
    if ns.RefreshCraft then ns.Try("RefreshCraft", ns.RefreshCraft) end
end

-- Puts on the current shopping list (or a new "Crafting" list) what the
-- bags and bank are short of for one more craft than they can make now; each press
-- after that is for one more. What you already have enough of stays off.
-- A list's "want" counts what you have too, so an item goes on with
-- the total needed, on top of what the list wanted for something else.
local run                  -- the presses so far: { name, list, crafts, base, left, have }
local function Owned(itemID) return ns.HaveCount({ id = itemID }) end

function ns.AddRecipeToList(recipe)
    if not (recipe and ns.AddToList) then return nil end
    local list = ns.CurrentList()
    local function Wanted(id)
        for _, item in ipairs(list and list.items or {}) do if item.id == id then return Number(item.want) or 0 end end
        return 0
    end
    -- The same run of presses, unless the bags or the list changed since.
    local same = run and run.name == recipe.name and run.list == list
    for _, reagent in ipairs(recipe.reagents) do
        if same and (run.have[reagent.id] ~= Owned(reagent.id) or run.left[reagent.id] ~= Wanted(reagent.id)) then same = false end
    end
    if same then
        run.crafts = run.crafts + 1
    else
        local can
        for _, reagent in ipairs(recipe.reagents) do
            local n = math.floor(Owned(reagent.id) / math.max(1, reagent.n))
            can = can and math.min(can, n) or n
        end
        run = { name = recipe.name, can = can or 0, crafts = 1, base = {}, left = {}, have = {} }
        for _, reagent in ipairs(recipe.reagents) do
            run.base[reagent.id] = math.max(Wanted(reagent.id), reagent.n * run.can)
        end
    end
    -- What vendors sell stays off the auction house list.
    local buy, vendor = {}, {}
    for _, reagent in ipairs(recipe.reagents) do
        local have = Owned(reagent.id)
        if ns.VendorSells(reagent.id) then
            local short = reagent.n * (run.can + run.crafts) - have
            if short > 0 then vendor[#vendor + 1] = ("%s x%d"):format(ItemName(reagent.id), short) end
        else
            local total = run.base[reagent.id] + reagent.n * run.crafts
            local more = total - Wanted(reagent.id)
            if total > have and more > 0 then buy[#buy + 1] = { id = reagent.id, more = more, short = total - have } end
        end
    end
    if #vendor > 0 then ns.Print(("Buy from a vendor: %s."):format(table.concat(vendor, ", "))) end
    if #buy > 0 then
        list = list or ns.NewList("Crafting")
        local names = {}
        for _, reagent in ipairs(buy) do
            local item = ns.AddToList(list, reagent.id, ItemName(reagent.id), reagent.more)
            names[#names + 1] = ("%s x%d"):format(item.name, reagent.short)
        end
        ns.Print(("On %s, still to buy: %s. Open it at the auction house, or with /auctionmate lists."):format(list.name, table.concat(names, ", ")))
        if ns.RefreshShopping then ns.RefreshShopping() end
    end
    run.list = list
    for _, reagent in ipairs(recipe.reagents) do
        run.have[reagent.id], run.left[reagent.id] = Owned(reagent.id), Wanted(reagent.id)
    end
    local times = run.crafts > 1 and (" (x%d)"):format(run.crafts) or ""
    if #buy > 0 then
        ns.CraftSaid(recipe, "shop", "Added to " .. list.name .. times)
        return list
    end
    local count = run.can + run.crafts
    ns.CraftSaid(recipe, "shop", #vendor > 0 and ("Nothing added%s: a vendor sells the rest"):format(times) or ("You have enough for %d"):format(count))
    return nil
end

----------------------------------------------------------------------------
-- Get these from my bank: one craft's reagents (a press each) from this
-- character's bank into the bags. At the bank it happens straight away;
-- elsewhere it's remembered and done when the bank next opens.
----------------------------------------------------------------------------

local bankOpen = false
local fetching             -- the ticker moving things, while it runs

local function Count(itemID, withBank)
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    if type(get) ~= "function" then return 0 end
    local ok, count = pcall(get, itemID, withBank and true or false)
    return ok and Number(count) or 0
end

-- In the bags, and in the bank (not counting the bags).
function ns.BagAndBank(itemID)
    local bags = Count(itemID, false)
    return bags, math.max(0, Count(itemID, true) - bags)
end

-- What to take from the bank so the bags hold one more craft's worth:
-- { { id, n, bags, bank, take } } for the reagents that are short in the
-- bags, and whether the bank has all that's short.
function ns.BankFetchPlan(recipe)
    if not (recipe and recipe.reagents and #recipe.reagents > 0) then return {}, false end
    local crafts
    for _, reagent in ipairs(recipe.reagents) do
        local bags = Count(reagent.id, false)
        local can = math.floor(bags / math.max(1, reagent.n))
        crafts = crafts and math.min(crafts, can) or can
    end
    local plan, enough = {}, true
    for _, reagent in ipairs(recipe.reagents) do
        local bags, bank = ns.BagAndBank(reagent.id)
        local short = math.max(0, reagent.n * ((crafts or 0) + 1) - bags)
        if short > 0 then
            local take = math.min(short, bank)
            if take < short then enough = false end
            if take > 0 then plan[#plan + 1] = { id = reagent.id, n = reagent.n, bags = bags, bank = bank, take = take } end
        end
    end
    return plan, enough and #plan > 0
end

-- The bank's containers: the bank itself and its bags (or tabs).
local function BankContainers()
    local ids, seen = {}, {}
    local function Add(id) id = Number(id); if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end end
    local index = Enum and Enum.BagIndex
    local named = 0
    if type(index) == "table" then
        Add(index.Bank)
        for name, id in pairs(index) do
            if type(name) == "string" and (name:match("^BankBag_%d+$") or name:match("^CharacterBankTab_%d+$")) then
                Add(id); named = named + 1
            end
        end
    end
    if named == 0 then
        local reagentBag = type(index) == "table" and Number(index.ReagentBag)
        Add(BANK_CONTAINER or -1)
        for bag = 5, 4 + (Number(NUM_BANKBAGSLOTS) or 7) do if bag ~= reagentBag then Add(bag) end end
    end
    table.sort(ids)
    return ids
end

local function BagContainers()
    local ids = {}
    for bag = 0, Number(NUM_BAG_SLOTS) or 4 do ids[#ids + 1] = bag end
    return ids
end

local function Slot(bag, slot)
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
    if ok and type(info) == "table" then return Number(info.itemID), Number(info.stackCount) or 1, info.isLocked end
end

-- Where `amount` of an item can go in the bags: a stack of it with room,
-- else an empty slot in a plain bag.
local function BagSpot(itemID, amount)
    local okStack, maxStack = pcall(C_Item.GetItemMaxStackCountByID or function() return 1 end, itemID)
    maxStack = okStack and Number(maxStack) or 1
    local empty
    for _, bag in ipairs(BagContainers()) do
        local okSlots, slots = pcall(C_Container.GetContainerNumSlots, bag)
        local _, _, family = pcall(C_Container.GetContainerNumFreeSlots, bag)
        for slot = 1, okSlots and Number(slots) or 0 do
            local id, count, locked = Slot(bag, slot)
            if id == itemID and not locked and count + amount <= maxStack then return bag, slot end
            if not id and not empty and (Number(family) or 0) == 0 then
                empty = { bag, slot }
            end
        end
    end
    if empty then return empty[1], empty[2] end
end

local function Stop(text)
    if fetching then fetching:Cancel(); fetching = nil end
    if text then
        ns.Print(text)
        -- In the cost panel too, when it was asked for there.
        if done and done.button == "bank" then
            done.bad = not text:find("^Took out")
            done.text = done.bad and "Not all of it: see chat" or "Taken out of the bank"
        end
    end
    -- BagMate's Recipes tab says it too, and lists again.
    if type(BagMate_RecipesDone) == "function" then pcall(BagMate_RecipesDone, text) end
    if ns.RefreshCraft then ns.Try("RefreshCraft", ns.RefreshCraft) end
    if ns.RefreshBankRecipes then ns.Try("RefreshBankRecipes", ns.RefreshBankRecipes) end
end

-- Takes `wanted` ({ [itemID] = how many }) out of the bank, one move at a
-- time (the game moves one stack at a time and needs a moment for each).
function ns.TakeFromBank(wanted)
    if fetching then return false end
    if InCombatLockdown and InCombatLockdown() then ns.Print("Not in a fight: try again after it."); return false end
    local left, got = {}, {}
    for id, n in pairs(wanted) do if n > 0 then left[id] = n end end
    if not next(left) then return false end
    local busy = 0
    fetching = C_Timer.NewTicker(0.3, function()
        if not bankOpen then
            ns.db.bankFetch = left
            return Stop("The bank closed: the rest is taken out next time you open it.")
        end
        if InCombatLockdown and InCombatLockdown() then
            ns.db.bankFetch = left
            return Stop("A fight started: the rest is taken out next time you open the bank.")
        end
        if CursorHasItem and CursorHasItem() then return end
        -- JunkMate or BagMate may be moving things: wait for them.
        if type(JunkMate_BankBusy) == "function" and select(2, pcall(JunkMate_BankBusy)) == true then
            busy = busy + 1
            if busy < 100 then return end
        end
        local id, need = next(left)
        if not id then
            ns.db.bankFetch = nil
            local names = {}
            for itemID, n in pairs(got) do names[#names + 1] = ("%s x%d"):format(ItemName(itemID), n) end
            table.sort(names)
            return Stop("Took out of the bank: " .. table.concat(names, ", ") .. ".")
        end
        local from
        for _, bag in ipairs(BankContainers()) do
            local okSlots, slots = pcall(C_Container.GetContainerNumSlots, bag)
            for slot = 1, okSlots and Number(slots) or 0 do
                local there, count, locked = Slot(bag, slot)
                if there == id then
                    if locked then return end   -- still moving: wait
                    from = from or { bag = bag, slot = slot, count = count }
                end
            end
        end
        if not from then
            left[id] = nil   -- no more in the bank
            return
        end
        local amount = math.min(need, from.count)
        if amount == from.count then
            local bag = BagSpot(id, amount)
            if not bag then
                ns.db.bankFetch = left
                return Stop("Your bags are full: make room and open the bank again for the rest.")
            end
            pcall(C_Container.UseContainerItem, from.bag, from.slot)
        else
            local bag, slot = BagSpot(id, amount)
            if not bag then
                ns.db.bankFetch = left
                return Stop("Your bags are full: make room and open the bank again for the rest.")
            end
            pcall(C_Container.SplitContainerItem, from.bag, from.slot, amount)
            pcall(C_Container.PickupContainerItem, bag, slot)
            if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
        end
        got[id] = (got[id] or 0) + amount
        left[id] = need - amount
        if left[id] <= 0 then left[id] = nil end
    end)
    return true
end

-- The button: at the bank, take them now; elsewhere, remember them.
function ns.FetchRecipeFromBank(recipe)
    local plan = ns.BankFetchPlan(recipe)
    if #plan == 0 then
        ns.Print("Your bank has none of what's missing for this.")
        ns.CraftSaid(recipe, "bank", "Your bank has none of it", true)
        return nil
    end
    local wanted, names = {}, {}
    for _, step in ipairs(plan) do
        wanted[step.id] = step.take
        names[#names + 1] = ("%s x%d"):format(ItemName(step.id), step.take)
    end
    if bankOpen then
        if ns.TakeFromBank(wanted) then ns.CraftSaid(recipe, "bank", "Taking it out of the bank...")
        elseif fetching then ns.CraftSaid(recipe, "bank", "Still taking things out of the bank...")
        else ns.CraftSaid(recipe, "bank", "Not in a fight: try again after it", true) end
        return "now"
    end
    ns.RememberRecipe(recipe, true)
    ns.Print(("%s is on AuctionMate's list beside your bank: next time you open it, press it there to take %s."):format(recipe.name or "This recipe", table.concat(names, ", ")))
    ns.CraftSaid(recipe, "bank", "On the list for your next bank visit")
    return "later"
end

-- The recipes you looked at lately (and the ones you asked for), so the
-- bank can offer their reagents: { name, reagents, seen, asked }.
local MAX_RECIPES = 8
function ns.RememberRecipe(recipe, asked)
    if not (ns.db and recipe and recipe.name and recipe.reagents and #recipe.reagents > 0) then return end
    local list = type(ns.db.recipes) == "table" and ns.db.recipes or {}
    ns.db.recipes = list
    local found
    for i, entry in ipairs(list) do if entry.name == recipe.name then found = table.remove(list, i); break end end
    local reagents = {}
    for _, reagent in ipairs(recipe.reagents) do reagents[#reagents + 1] = { id = reagent.id, n = reagent.n } end
    table.insert(list, 1, { name = recipe.name, reagents = reagents, seen = time(),
        asked = asked or (found and found.asked) or nil })
    while #list > MAX_RECIPES do table.remove(list) end
end
function ns.ForgetAsked(name)
    for _, entry in ipairs(ns.db and type(ns.db.recipes) == "table" and ns.db.recipes or {}) do
        if entry.name == name then entry.asked = nil end
    end
end

function ns.BankOpenChanged(open)
    bankOpen = open and true or false
    -- 1.0.11 took them out by itself; now the list beside the bank does.
    if ns.db and type(ns.db.bankFetch) == "table" then ns.db.bankFetch = nil end
    if ns.ShowBankRecipes then
        if bankOpen and C_Timer and C_Timer.After then
            -- A moment for the bank's contents to arrive.
            C_Timer.After(0.5, function() if bankOpen then ns.Try("ShowBankRecipes", ns.ShowBankRecipes, true) end end)
        else
            ns.Try("ShowBankRecipes", ns.ShowBankRecipes, bankOpen)
        end
    end
end
function ns.BankIsOpen() return bankOpen end

panel.bank = CreateFrame("Button", nil, panel)
panel.bank:SetSize(WIDTH - 20, 24)
do
    local bg = panel.bank:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.08)
    local hover = panel.bank:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.12)
    panel.bank.label = panel.bank:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.bank.label:SetPoint("CENTER")
    panel.bank.label:SetText("Get these from my bank")
end
panel.bank:SetScript("OnEnter", function(self)
    if not ns.PadHints.Own(self, "ANCHOR_RIGHT") then return end
    GameTooltip:AddLine("Get these from my bank")
    GameTooltip:AddLine("Takes one craft's reagents out of this character's bank into your bags (a press each). At the bank it happens straight away. Anywhere else, the recipe goes to the top of AuctionMate's list beside your bank: press it there.", 1, 1, 1, true)
    for _, step in ipairs(ns.BankFetchPlan(ns.SelectedRecipe())) do
        GameTooltip:AddDoubleLine(ItemName(step.id), ("take %d (bank has %d)"):format(step.take, step.bank), 1, 1, 1, 0.6, 0.9, 0.6)
    end
    GameTooltip:Show()
end)
panel.bank:SetScript("OnLeave", function() GameTooltip:Hide() end)
panel.bank:SetScript("OnClick", function() ns.FetchRecipeFromBank(ns.SelectedRecipe()) end)

panel.note = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
panel.note:SetWidth(WIDTH - 20)
panel.note:SetJustifyH("LEFT")
panel.note:SetWordWrap(true)
panel.done = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
panel.done:SetWidth(WIDTH - 20)
panel.done:SetJustifyH("CENTER")
panel.done:SetWordWrap(false)
panel.done:Hide()

local function Money(copper) return copper and ns.MoneyText(copper) or "|cff808080no price|r" end

local function Place(line, y)
    line.left:ClearAllPoints()
    line.left:SetPoint("TOPLEFT", 10, y)
    line.left:SetPoint("RIGHT", -86, 0)
    line.right:ClearAllPoints()
    line.right:SetPoint("TOPRIGHT", -10, y)
end

-- The profession window the game is showing.
local function ProfessionWindow()
    -- CraftingMate's window stands in for the game's (which waits unseen).
    if type(CraftingMate_Window) == "function" then
        local ok, mate = pcall(CraftingMate_Window)
        if ok and mate then return mate end
    end
    -- The game's window is up but CraftingMate keeps it unseen: nothing to
    -- sit beside (the panel would float there on its own).
    if type(CraftingMate_GameHidden) == "function" then
        local ok, hidden = pcall(CraftingMate_GameHidden)
        if ok and hidden then return nil end
    end
    for _, name in ipairs({ "ProfessionsFrame", "TradeSkillFrame" }) do
        local frame = _G[name]
        if frame and frame.IsShown and frame:IsShown() then return frame end
    end
end

-- Beside the window: on its right, or its left when there's no room.
-- How far anything shown sticks out of the window on each side (its own
-- frames: Forever's profession window has a column of profession tabs past
-- its right edge), so the panel sits clear of them.
local function Overhang(window)
    local left, right = window.GetLeft and window:GetLeft(), window.GetRight and window:GetRight()
    if type(left) ~= "number" or type(right) ~= "number" then return 0, 0 end
    local outLeft, outRight = 0, 0
    local ok, children = pcall(function() return { window:GetChildren() } end)
    for _, child in ipairs(ok and children or {}) do
        local okShown, shown = pcall(child.IsVisible, child)
        if okShown and shown then
            local okEdges, l, r = pcall(function() return child:GetLeft(), child:GetRight() end)
            -- Only what's plainly part of the window (at most 120 past its
            -- edge), not a frame placed somewhere else on the screen.
            if okEdges and type(l) == "number" and type(r) == "number" then
                if r - right <= 120 then outRight = math.max(outRight, r - right) end
                if left - l <= 120 then outLeft = math.max(outLeft, left - l) end
            end
        end
    end
    return outLeft, outRight
end

-- In CraftingMate's window, the panel is part of it: in the column at its
-- right, moving, scaling and closing with it. Anywhere else it floats beside
-- the window, as before.
local function Dock()
    if type(CraftingMate_Dock) ~= "function" then return nil end
    local ok, dock = pcall(CraftingMate_Dock)
    return ok and type(dock) == "table" and dock or nil
end

local function Anchor(window)
    local dock = Dock()
    if dock then
        if panel:GetParent() ~= dock then
            panel:SetParent(dock)
            panel:SetClampedToScreen(false)
        end
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", dock, "TOPLEFT", 0, 0)
        panel:SetPoint("TOPRIGHT", dock, "TOPRIGHT", 0, 0)
        -- On CraftingMate's layer, which moves up over an open quest window.
        local okStrata, strata = pcall(dock.GetFrameStrata, dock)
        if okStrata and Text(strata) and panel.strata ~= strata then
            panel.strata = strata
            pcall(panel.SetFrameStrata, panel, strata)
        end
        pcall(panel.SetFrameLevel, panel, (tonumber(dock:GetFrameLevel()) or 1) + 5)
        return
    end
    if panel:GetParent() ~= UIParent then
        panel:SetParent(UIParent)
        panel:SetFrameStrata("HIGH")
        panel.strata = nil
        panel:SetClampedToScreen(true)
    end
    panel:ClearAllPoints()
    local outLeft, outRight = Overhang(window)
    local right = window.GetRight and window:GetRight()
    local screen = UIParent.GetRight and UIParent:GetRight()
    if type(right) == "number" and type(screen) == "number" and right + outRight + 6 + WIDTH > screen then
        panel:SetPoint("TOPRIGHT", window, "TOPLEFT", -(outLeft + 6), 0)
    else
        panel:SetPoint("TOPLEFT", window, "TOPRIGHT", outRight + 6, 0)
    end
end
ns.CraftOverhang = Overhang

function ns.RefreshCraft()
    local window = ProfessionWindow()
    if not (window and ns.Active() and ns.db.craft) then panel:Hide(); return end
    local recipe = ns.SelectedRecipe()
    if not recipe then panel:Hide(); return end
    ns.RememberRecipe(recipe)
    local figures = ns.CraftNumbers(recipe)
    panel.title:SetText("Cost and profit" .. (recipe.name and (": " .. recipe.name) or ""))
    local shown = math.min(#figures.rows, MAX_ROWS)
    for i = 1, MAX_ROWS do
        local line, row = panel.rows[i], figures.rows[i]
        if row and i <= shown then
            line.left:SetText(("%s x%d%s"):format(row.name, row.n, row.vendor and " |cffaaaaaa(vendor)|r" or ""))
            line.right:SetText(Money(row.total))
            line.left:Show(); line.right:Show()
        else
            line.left:Hide(); line.right:Hide()
        end
    end
    local y = -20 - (shown + 1) * ROW
    Place(panel.cost, y)
    panel.cost.left:SetText(#figures.missing > 0 and "Cost (priced reagents)" or "Cost")
    panel.cost.right:SetText(ns.MoneyText(figures.cost))
    y = y - 20
    Place(panel.sells, y)
    if recipe.out then
        local made = recipe.made or 1
        panel.sells.left:SetText(made == 1 and "Sells for, after the cut" or ("Sells for (%s made), after the cut"):format(made % 1 == 0 and tostring(made) or ("about " .. math.floor(made + 0.5))))
        panel.sells.right:SetText(Money(figures.sells))
    else
        panel.sells.left:SetText("Makes no item to sell")
        panel.sells.right:SetText("")
    end
    y = y - 20
    Place(panel.profit, y)
    if figures.profit then
        panel.profit.left:SetText(figures.profit >= 0 and "Profit" or "Loss")
        panel.profit.right:SetText((figures.profit >= 0 and "|cff50d050" or "|cffff5050") .. ns.MoneyText(math.abs(figures.profit)) .. "|r")
        panel.profit.left:Show(); panel.profit.right:Show()
    else
        panel.profit.left:Hide(); panel.profit.right:Hide()
    end
    y = ns.ShowSupply(recipe, y - 22) + 20
    local notes = {}
    if #figures.missing > 0 then
        notes[#notes + 1] = "No auction price yet for " .. table.concat(figures.missing, ", ") .. "."
    end
    if recipe.out and not figures.each then notes[#notes + 1] = "No auction price yet for what it makes." end
    if #notes > 0 then notes[#notes + 1] = "Search for them at the auction house and AuctionMate remembers the prices." end
    panel.note:ClearAllPoints()
    panel.note:SetPoint("TOPLEFT", 10, y - 20)
    panel.note:SetText(table.concat(notes, " "))
    panel.note:SetShown(#notes > 0)
    local bottom = y - 26 - (#notes > 0 and 40 or 0)
    panel.shop:ClearAllPoints()
    panel.shop:SetPoint("TOPLEFT", 10, bottom)
    -- Which helps here: your alts hold more than you (green on "Get these
    -- from my alts"), or nobody has them (gold on "Buy these").
    local supply = ns.lastSupply
    local mine = 0
    for _, char in ipairs(supply and supply.chars or {}) do if char.me then mine = char.crafts end end
    local altsHelp = supply and supply.altGlance and supply.together > mine
    local nobody = supply and supply.together == 0
    panel.shop.label:SetTextColor(nobody and 1 or 0.9, nobody and 0.82 or 0.9, nobody and 0.3 or 0.9)
    panel.plan.label:SetTextColor(altsHelp and 0.4 or 0.9, altsHelp and 0.9 or 0.9, altsHelp and 0.4 or 0.9)
    panel.altsHelp, panel.nobodyHas = altsHelp, nobody
    -- With all of it in hand, buying is for making more.
    panel.shop.label:SetText(mine > 0 and "Buy more: add to shopping list" or "Buy these: add to shopping list")
    -- Only when your alts hold something that gets you more.
    if altsHelp and type(AltGlance_PlanAdd) == "function" and recipe.name then
        panel.plan:ClearAllPoints()
        panel.plan:SetPoint("TOPLEFT", 10, bottom - 30)
        panel.plan:Show()
        bottom = bottom - 30
    else
        panel.plan:Hide()
    end
    -- Your bank holds some of what the bags are short of, or all of it: said
    -- in words, and green for all.
    local fetch, enough = ns.BankFetchPlan(recipe)
    if #fetch > 0 then
        panel.bank:ClearAllPoints()
        panel.bank:SetPoint("TOPLEFT", 10, bottom - 30)
        panel.bank.label:SetText(enough and "Get these from my bank: all of them" or "Get these from my bank: some of them")
        panel.bank.label:SetTextColor(enough and 0.4 or 0.9, enough and 0.9 or 0.9, enough and 0.4 or 0.9)
        panel.bank:Show()
        bottom = bottom - 30
    else
        panel.bank:Hide()
    end
    -- What the last press did, for this recipe.
    if done and done.name ~= recipe.name then done = nil end
    local height = -bottom + 34
    panel.done:SetShown(done ~= nil)
    if done then
        panel.done:SetText(done.text)
        if done.bad then panel.done:SetTextColor(1, 0.55, 0.45) else panel.done:SetTextColor(0.4, 0.9, 0.4) end
        panel.done:ClearAllPoints()
        panel.done:SetPoint("TOPLEFT", 10, bottom - 32)
        local more = 20
        local dock = Dock()
        local okRoom, room = pcall(function() return dock and dock:GetHeight() end)
        room = okRoom and Number(room) or nil
        if room and room > 0 and height + more > room then
            -- No room below: on the button that was pressed.
            panel.done:Hide()
            local button = panel[done.button]
            button.label:SetText(done.text)
            if done.bad then button.label:SetTextColor(1, 0.55, 0.45) else button.label:SetTextColor(0.4, 0.9, 0.4) end
        else
            height = height + more
        end
    end
    panel:SetHeight(height)
    Anchor(window)
    panel:Show()
    return figures
end

local function ClassColour(classFile)
    local colour = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if colour then return colour.r, colour.g, colour.b end
    return 1, 1, 1
end

-- A wrapped line's height (Forever reports one line for a wrapped label
-- with no height of its own, so it gets room, is measured, then fitted).
local function Measure(label)
    label:SetHeight(1000)
    local ok, height = pcall(label.GetStringHeight, label)
    height = ok and Number(height) or 12
    height = math.max(12, math.ceil(height))
    label:SetHeight(height)
    return height
end

-- "On your characters": each one holding a reagent, how many they can
-- make, and what they hold of each; then all together. Returns the y
-- below it.
function ns.ShowSupply(recipe, y)
    local supply = ns.CraftSupply(recipe)
    ns.lastSupply = supply
    for i = 1, MAX_CHARS do
        panel.whoLines[i].left:Hide(); panel.whoLines[i].right:Hide(); panel.whoHave[i]:Hide()
    end
    local shown = 0
    panel.who:ClearAllPoints()
    panel.who:SetPoint("TOPLEFT", 10, y)
    panel.who:SetTextColor(0.85, 0.63, 0.40)
    panel.who:Show()
    y = y - 16
    for i = 1, #supply.chars do
        local char = supply.chars[i]
        local holds = false
        for _, n in pairs(char.have) do if n > 0 then holds = true end end
        if (holds or char.me) and shown < MAX_CHARS then
            shown = shown + 1
            local line, have = panel.whoLines[shown], panel.whoHave[shown]
            Place(line, y)
            line.left:SetText(char.name .. ((char.me and char.name ~= "You") and " (you)" or ""))
            line.left:SetTextColor(ClassColour(char.classFile))
            line.right:SetText(char.crafts > 0 and ("|cff50d050makes " .. char.crafts .. "|r") or "|cffaaaaaamakes 0|r")
            line.left:Show(); line.right:Show()
            local parts = {}
            for _, reagent in ipairs(recipe.reagents) do
                parts[#parts + 1] = ("%s %d/%d"):format(ItemName(reagent.id), char.have[reagent.id] or 0, reagent.n)
            end
            have:ClearAllPoints()
            have:SetPoint("TOPLEFT", 20, y - 14)
            have:SetText(table.concat(parts, ",  "))
            have:Show()
            y = y - 14 - Measure(have) - 4
        end
    end
    -- More with everything in one place than anyone has alone.
    local best = supply.chars[1] and supply.chars[1].crafts or 0
    if supply.together > best then
        Place(panel.together, y)
        panel.together.left:SetText("All together |cffaaaaaa(mailed to one)|r")
        panel.together.right:SetText("|cff50d050makes " .. supply.together .. "|r")
        panel.together.left:Show(); panel.together.right:Show()
        y = y - 16
    else
        panel.together.left:Hide(); panel.together.right:Hide()
    end
    if not supply.altGlance then
        Place(panel.together, y)
        panel.together.left:SetText("|cffaaaaaaAltGlance adds your other characters here|r")
        panel.together.right:SetText("")
        panel.together.left:Show()
        y = y - 16
    end
    return y
end

-- While a profession window is open, the panel follows the selected
-- recipe, the prices, your bags and where the window is. It looks twice a
-- second but only works the figures out again when one of those changed
-- (and every 5 seconds regardless, for your other characters' stock).
local bagsChanged = 0
local function InputsKey()
    local id = type(CraftingMate_Recipe) == "function" and select(2, pcall(CraftingMate_Recipe)) or nil
    id = Number(id)
    local form = ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm
    if not id and form and form.GetRecipeInfo then
        local ok, info = pcall(form.GetRecipeInfo, form)
        if ok and type(info) == "table" then id = Number(info.recipeID) end
    end
    id = id or current
    if not id and GetTradeSkillSelectionIndex then
        local ok, index = pcall(GetTradeSkillSelectionIndex)
        id = ok and Usable(index) and ("old " .. tostring(index)) or nil
    end
    local window = ProfessionWindow()
    local left = window and window.GetLeft and window:GetLeft()
    local junk = type(JunkMateDB) == "table" and type(JunkMateDB.auction) == "table" and JunkMateDB.auction[ns.RealmKey()]
    return table.concat({ tostring(id), tostring(ns.priceVersion or 0), tostring(bagsChanged),
        tostring(Usable(left) and math.floor(left) or ""), tostring(ns.db and ns.db.craft),
        tostring(type(junk) == "table" and junk.lastScan or "") }, "|")
end

local watcher = CreateFrame("Frame")
local elapsedTotal, sinceFull, lastKey, lastMate = 0, 0, nil, nil
watcher:SetScript("OnUpdate", function(_, elapsed)
    elapsedTotal = elapsedTotal + elapsed
    -- Another recipe picked in CraftingMate: at once, so its neighbour's
    -- figures never stand beside it.
    local _, mate = pcall(CraftingMate_Recipe or tostring, "")
    if mate ~= lastMate then
        lastMate = mate
        if type(mate) == "number" then elapsedTotal = math.max(elapsedTotal, 0.5) end
    end
    if elapsedTotal < 0.5 then return end
    sinceFull = sinceFull + elapsedTotal
    elapsedTotal = 0
    local ok, key = pcall(InputsKey)
    if ok and key == lastKey and sinceFull < 5 and not namesWanted then return end
    lastKey, sinceFull, namesWanted = ok and key or nil, 0, false
    ns.Try("RefreshCraft", ns.RefreshCraft)
end)
watcher:Hide()
ns.craftWatcher = watcher

local events = CreateFrame("Frame")
for _, event in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED",
        "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do
    pcall(events.RegisterEvent, events, event)
end
local function IsBanker(kind)
    local types = Enum and Enum.PlayerInteractionType
    return types and types.Banker ~= nil and kind == types.Banker
end
events:SetScript("OnEvent", function(_, event, kind)
    if event == "BANKFRAME_OPENED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and IsBanker(kind)) then
        if not ns.BankIsOpen() then ns.Try("BankOpenChanged", ns.BankOpenChanged, true) end
        return
    elseif event == "BANKFRAME_CLOSED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and IsBanker(kind)) then
        ns.Try("BankOpenChanged", ns.BankOpenChanged, false)
        return
    elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" or event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
        return
    end
    if event == "BAG_UPDATE_DELAYED" then
        bagsChanged = bagsChanged + 1
        if ns.RefreshBankRecipes then ns.Try("RefreshBankRecipes", ns.RefreshBankRecipes) end
        return
    end
    if event == "TRADE_SKILL_CLOSE" then
        watcher:Hide()
        panel:Hide()
        current = nil
    else
        watcher:Show()
        ns.Try("RefreshCraft", ns.RefreshCraft)
    end
end)

-- The modern window says which recipe was picked.
if EventRegistry and EventRegistry.RegisterCallback then
    pcall(EventRegistry.RegisterCallback, EventRegistry, "ProfessionsRecipeListMixin.Event.OnRecipeSelected", function(_, info)
        if type(info) == "table" and Number(info.recipeID) then
            current = info.recipeID
            ns.Try("RefreshCraft", ns.RefreshCraft)
        end
    end, panel)
end

function ns.CraftPanel() return panel end

----------------------------------------------------------------------------
-- Beside the bank: your recent recipes, each pressed to take one craft's
-- reagents out of the bank (the ones you asked for at the crafting panel
-- first).
----------------------------------------------------------------------------

local bankPanel
local BANK_ROWS = 6
local function BankPanel()
    if bankPanel then return bankPanel end
    bankPanel = CreateFrame("Frame", "AuctionMateBankRecipes", UIParent)
    bankPanel:SetSize(330, 60)
    bankPanel:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -140)
    bankPanel:SetFrameStrata("HIGH")
    bankPanel:EnableMouse(true)
    local bg = bankPanel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.06, 0.07, 0.94)
    bankPanel.title = bankPanel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bankPanel.title:SetPoint("TOPLEFT", 10, -8)
    bankPanel.title:SetText("Recipe reagents from your bank")
    bankPanel.hint = bankPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    bankPanel.hint:SetPoint("TOPLEFT", 10, -24)
    bankPanel.hint:SetText("Press a recipe to take what one more craft needs.")
    bankPanel.close = CreateFrame("Button", nil, bankPanel)
    bankPanel.close:SetSize(22, 22)
    bankPanel.close:SetPoint("TOPRIGHT", -4, -4)
    bankPanel.close.label = bankPanel.close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bankPanel.close.label:SetPoint("CENTER")
    bankPanel.close.label:SetText("X")
    bankPanel.close:SetScript("OnClick", function() bankPanel:Hide() end)
    bankPanel.rows = {}
    for i = 1, BANK_ROWS do
        local row = CreateFrame("Button", nil, bankPanel)
        row:SetSize(310, 38)
        row:SetPoint("TOPLEFT", 10, -40 - (i - 1) * 42)
        local rowBg = row:CreateTexture(nil, "BACKGROUND")
        rowBg:SetAllPoints()
        rowBg:SetColorTexture(1, 1, 1, 0.06)
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.12)
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 6, -4)
        row.name:SetPoint("RIGHT", -6, 0)
        row.name:SetJustifyH("LEFT")
        row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.detail:SetPoint("TOPLEFT", 6, -20)
        row.detail:SetPoint("RIGHT", -6, 0)
        row.detail:SetJustifyH("LEFT")
        row:SetScript("OnClick", function(self)
            if not self.recipe then return end
            local how = ns.FetchRecipeFromBank(self.recipe)
            if how == "now" then ns.ForgetAsked(self.recipe.name) end
            ns.RefreshBankRecipes()
        end)
        bankPanel.rows[i] = row
    end
    -- Not handed to the controller: the bank window (BagMate's or the
    -- game's) keeps it. As its own controller window this little list took
    -- the cursor at every bank visit, and the bank seemed stuck until B
    -- closed it. Mouse and touch press it as before.
    bankPanel:Hide()
    return bankPanel
end

-- What one row says: the recipe, and each reagent's take and bank count.
function ns.BankRecipeLine(entry)
    local plan, enough = ns.BankFetchPlan(entry)
    local parts = {}
    for _, step in ipairs(plan) do
        parts[#parts + 1] = ("%s x%d (bank %d)"):format(ItemName(step.id), step.take, step.bank)
    end
    local name = entry.name .. (entry.asked and "  |cff50d050you asked for this|r" or "")
    if #plan == 0 then return name, "Your bank has none of what's missing.", false end
    return name, "Takes " .. table.concat(parts, ", ") .. (enough and "" or "; not enough for a whole craft"), enough
end

-- The recipes worth offering at the bank: the ones you asked for first,
-- then the most recently looked at; only those the bank can help with
-- (and the ones you asked for).
function ns.BankRecipeList()
    local list = ns.db and type(ns.db.recipes) == "table" and ns.db.recipes or {}
    local order = {}
    for _, entry in ipairs(list) do if entry.asked then order[#order + 1] = entry end end
    for _, entry in ipairs(list) do if not entry.asked then order[#order + 1] = entry end end
    local useful = {}
    for _, entry in ipairs(order) do
        local okPlan, plan = pcall(ns.BankFetchPlan, entry)
        if entry.asked or (okPlan and type(plan) == "table" and #plan > 0) then useful[#useful + 1] = entry end
    end
    return useful
end

-- For BagMate's Recipes tab (its bank window shows the list itself, where
-- the controller can reach it): { name, detail, enough, asked, icon, takes }.
function AuctionMate_BankRecipes()
    local out = {}
    for _, entry in ipairs(ns.BankRecipeList()) do
        local _, detail, enough = ns.BankRecipeLine(entry)
        local takes = {}
        local okPlan, plan = pcall(ns.BankFetchPlan, entry)
        for _, step in ipairs(okPlan and plan or {}) do
            local okIcon, icon = pcall(C_Item.GetItemIconByID, step.id)
            takes[#takes + 1] = { id = step.id, name = ItemName(step.id), take = step.take, bank = step.bank, icon = okIcon and icon or nil }
        end
        local first = entry.reagents and entry.reagents[1]
        local okIcon, icon = pcall(C_Item.GetItemIconByID, first and first.id)
        out[#out + 1] = { name = entry.name, detail = detail, enough = enough and true or false, asked = entry.asked and true or false,
            icon = okIcon and icon or nil, takes = takes }
    end
    return out
end

-- Takes one craft's worth of a recipe's reagents out of the open bank.
-- true when it started; false and why when it can't.
function AuctionMate_TakeBankRecipe(name)
    if not bankOpen then return false, "The bank isn't open." end
    if fetching then return false, "Still taking the last one out." end
    for _, entry in ipairs(ns.db and type(ns.db.recipes) == "table" and ns.db.recipes or {}) do
        if entry.name == name then
            local how = ns.FetchRecipeFromBank(entry)
            if how == "now" then ns.ForgetAsked(entry.name); return true end
            return false, "Your bank has none of what's missing for this."
        end
    end
    return false, "AuctionMate doesn't know that recipe any more."
end
function AuctionMate_BankRecipesBusy() return fetching ~= nil end

function ns.RefreshBankRecipes()
    if not (bankPanel and bankPanel:IsShown()) then return end
    local order = ns.BankRecipeList()
    if #order == 0 then bankPanel:Hide(); return end
    local shown = 0
    for i = 1, BANK_ROWS do
        local row, entry = bankPanel.rows[i], order[i]
        if entry then
            local name, detail, enough = ns.BankRecipeLine(entry)
            row.recipe = entry
            row.name:SetText(name)
            row.detail:SetText(detail)
            row.detail:SetTextColor(enough and 0.45 or 0.6, enough and 0.9 or 0.6, enough and 0.45 or 0.6)
            row:Show()
            shown = i
        else
            row.recipe = nil
            row:Hide()
        end
    end
    bankPanel:SetHeight(48 + shown * 42)
end

-- Shown at the bank when there are recipes to offer; gone when it closes.
function ns.ShowBankRecipes(open)
    if not open then
        if bankPanel then bankPanel:Hide() end
        return
    end
    if not (ns.db and ns.db.craft ~= false) then return end
    -- BagMate's bank window has a Recipes tab for them.
    if type(BagMate_ShowsRecipes) == "function" and select(2, pcall(BagMate_ShowsRecipes)) == true then
        if bankPanel then bankPanel:Hide() end
        return
    end
    if #ns.BankRecipeList() == 0 then return end
    BankPanel():Show()
    ns.RefreshBankRecipes()
end
function ns.BankRecipesPanel() return bankPanel end
