-- AuctionMate's own logic against the fake API in wow_stub.lua.

local clock = 1800000000
time = function() return clock end
GetRealmName = function() return "Forever" end
local VENDOR = { [2589] = 13, [2592] = 5000 }
C_Item = {
    GetItemID = function(location) return location.itemID end,
    GetItemInfo = function(id) return "item", "link", 1, 5, 1, "", "", 20, "", 0, VENDOR[id] or 0 end,
}
-- The game's look-up answers: listings by item.
LISTINGS = {}
C_AuctionHouse = {
    GetNumCommoditySearchResults = function(id) return #(LISTINGS[id] or {}) end,
    GetCommoditySearchResultInfo = function(id, i) return LISTINGS[id][i] end,
    GetNumItemSearchResults = function() return 0 end,
}

-- The game's Sell tab: a sell frame with a slot, a price box and Post.
local function SellFrame()
    local frame = CreateFrame("Frame")
    frame.slot = nil
    frame.GetItem = function(self) return self.slot end
    frame.PriceInput = { amount = 0 }
    frame.PriceInput.GetAmount = function(self) return self.amount end
    frame.PriceInput.SetAmount = function(self, v) self.amount = v end
    frame.PostButton = CreateFrame("Button")
    return frame
end
AuctionHouseFrame = CreateFrame("Frame")
AuctionHouseFrame.CommoditiesSellFrame = SellFrame()
AuctionHouseFrame.ItemSellFrame = SellFrame()
AuctionHouseFrame.ItemSellFrame:Hide()
local sell = AuctionHouseFrame.CommoditiesSellFrame

local ns = LoadAddon(ADDON_DIR, "AuctionMate")
local function check(cond, what) if not cond then error("CHECK FAILED: " .. what, 2) end; io.write("pass  ", what, "\n") end
local function RunAfters() local list = AFTERS; AFTERS = {}; for _, fn in ipairs(list) do fn() end end
local function NoteText()
    for _, f in ipairs(Frames()) do
        if rawget(f, "__text") and f.__text:find("listed", 1, true) and f.__shown then return f.__text end
    end
    return ""
end
local function BigText()
    for _, f in ipairs(Frames()) do
        local text = rawget(f, "__text")
        if text and (text:find("Price it at", 1, true) or text:find("Priced at the suggestion", 1, true)) and f.__shown then return text end
    end
    return ""
end
local function Put(itemID, listings)
    sell.slot = { itemID = itemID }
    sell.PriceInput.amount = 9999   -- the game's own default
    LISTINGS[itemID] = listings
    Fire("COMMODITY_SEARCH_RESULTS_UPDATED", itemID)
    RunAfters()
end

Fire("ADDON_LOADED", "AuctionMate")
check(ns.db.enabled and ns.db.undercut == "copper" and ns.db.warn, "settings start with their defaults")
-- The side panels first; the window has its own tests at the end.
check(ns.db.house == true, "AuctionMate's own window is on")
ns.db.house = false
Fire("PLAYER_LOGIN")
check(PRINTED[#PRINTED]:find("Suggests a price", 1, true), "a new install gets one welcome line")
Fire("AUCTION_HOUSE_SHOW")

-- Pricing.
check(ns.PostPrice(1000) == 999 and ns.PostPrice(1000, true) == 1000, "1 copper under the lowest, never under your own")
ns.db.undercut = "percent"
check(ns.PostPrice(1000) == 950 and ns.PostPrice(123456) == 117200, "5% under, in whole silver above a gold")
ns.db.undercut = "match"
check(ns.PostPrice(1000) == 1000, "or the same as the lowest")
ns.db.undercut = "copper"

Put(2589, { { unitPrice = 120, quantity = 5 }, { unitPrice = 100, quantity = 20 }, { unitPrice = 300, quantity = 1 } })
check(sell.PriceInput.amount == 9999, "it never types into the game's price box (that taints the sell window)")
check(ns.SuggestedPrice(2589) == 99 and BigText():find("Price it at", 1, true) and BigText():find("1 copper under the lowest listing", 1, true),
    "it suggests 1c under the lowest listing, in large text under Post: " .. BigText())
check(NoteText():find("Lowest listed: 1c 0c", 1, true) or NoteText():find("Lowest listed: 1s", 1, true) or NoteText():find("Lowest listed: 100c", 1, true) or NoteText():find("Lowest listed:", 1, true),
    "a line above Post says the lowest listing: " .. NoteText())
check(ns.UsualPrice(2589) == 100, "and the lowest is remembered as today's price")
check(AuctionMate_PriceOf(2589) == 100 and AuctionMate_PriceOf(999999) == nil and AuctionMate_PriceOf(nil) == nil, "and other addons can ask for it")

-- Type the suggestion and the line says so.
sell.PriceInput.amount = 99
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
RunAfters()
check(sell.PriceInput.amount == 99 and BigText():find("Priced at the suggestion", 1, true), "typing the suggested price turns the line green: " .. BigText())

-- Your own listing is the lowest: match it.
sell.slot = nil
for _, fn in ipairs({ Frames()[#Frames()] }) do end
local watcher
-- The sell window's timer: the first one made (Sell.lua loads before Craft.lua).
for _, f in ipairs(Frames()) do if f.__scripts.OnUpdate and f ~= ns.rereadFrame and not watcher then watcher = f end end
watcher.__scripts.OnUpdate(watcher, 1)
Put(2589, { { unitPrice = 90, quantity = 5, containsOwnerItem = true }, { unitPrice = 100, quantity = 20 } })
check(ns.SuggestedPrice(2589) == 90 and BigText():find("the same as your own listing", 1, true), "when the lowest listing is yours, it suggests matching it rather than undercutting you")

-- Warnings: far below the usual, and below what a vendor pays.
sell.slot = nil
watcher.__scripts.OnUpdate(watcher, 1)
for day = 1, 3 do
    clock = clock + 86400
    ns.NotePrice(2592, 20000)
end
Put(2592, { { unitPrice = 5201, quantity = 1 } })
sell.PriceInput.amount = 5200
watcher.__scripts.OnUpdate(watcher, 1)
check(NoteText():find("A vendor pays more", 1, true), "it warns when a vendor pays more than the auction would: " .. NoteText())
VENDOR[2592] = 100
watcher.__scripts.OnUpdate(watcher, 1)
check(NoteText():find("under half the usual price", 1, true), "and when the price is under half the usual: " .. NoteText())
sell.PriceInput.amount = 19000
watcher.__scripts.OnUpdate(watcher, 1)
check(not NoteText():find("\n", 1, true), "but not at a normal price: " .. NoteText())

-- Only 14 days are kept; JunkMate's prices stand in for items not seen.
clock = clock + 20 * 86400
ns.NotePrice(2592, 30000)
check(ns.UsualPrice(2592) == 30000, "only the last 14 days count")
JunkMateDB = { auction = { ["Forever-Alliance"] = { prices = { [4306] = 777 } } } }
local price, source = ns.UsualPrice(4306)
check(price == 777 and source == "JunkMate", "JunkMate's auction prices stand in for items AuctionMate hasn't seen")
JunkMateDB.auction["Forever-Alliance"].seen = { [4306] = clock - 40 * 86400 }
check(ns.UsualPrice(4306) == nil, "but not one JunkMate itself thinks too old to act on (30 days)")
JunkMateDB.auction["Forever-Alliance"].seen = nil
check(ns.PriceWord("AuctionMate", 3) == "usual (over 3 days)" and ns.PriceWord("AuctionMate", 1) == "last seen"
    and ns.PriceWord("JunkMate", nil, true) == "Last seen (JunkMate's read)", "a price says how much it rests on")

-- Switched off, or with Auctionator: the sell window is left alone.
ns.db.enabled = false
sell.slot = nil
watcher.__scripts.OnUpdate(watcher, 1)
Put(4306, { { unitPrice = 500, quantity = 1 } })
check(sell.PriceInput.amount == 9999 and BigText() == "", "switched off, it suggests nothing")
ns.db.enabled = true
Auctionator = {}
sell.slot = nil
watcher.__scripts.OnUpdate(watcher, 1)
Put(4306, { { unitPrice = 500, quantity = 1 } })
check(sell.PriceInput.amount == 9999, "with Auctionator installed, AuctionMate stays out of its way")
Auctionator = nil

-- Settings rows and commands.
local rows = ns.OptionRows()
check(#rows == 9, "the settings have nine rows")
check(ns.db.usableBy == true and ns.db.usableByAll == false, "Usable by starts on blue gear and better")
rows[8].__scripts.OnClick(rows[8])
check(ns.db.usableBy == true and ns.db.usableByAll == true, "the Usable by row goes on to all gear")
rows[8].__scripts.OnClick(rows[8])
check(ns.db.usableBy == false and ns.db.usableByAll == false, "then off")
rows[8].__scripts.OnClick(rows[8])
check(ns.db.usableBy == true and ns.db.usableByAll == false, "and back to blue gear and better")
rows[2].__scripts.OnClick(rows[2])
check(ns.db.undercut == "percent", "the price row cycles the undercut")
SlashCmdList.AUCTIONMATE("undercut")
check(ns.db.undercut == "match" and PRINTED[#PRINTED]:find("the same as the lowest", 1, true), "/auctionmate undercut too")
SlashCmdList.AUCTIONMATE("off")
check(not ns.db.enabled, "/auctionmate off")
SlashCmdList.AUCTIONMATE("on")
local before = #PRINTED
SlashCmdList.AUCTIONMATE("debug")
check(PRINTED[before + 1]:find("version", 1, true), "/auctionmate debug starts with the version")
SlashCmdList.AUCTIONMATE("")
SlashCmdList.AUCTIONMATE("help")
Fire("AUCTION_HOUSE_CLOSED")

-- 0.2.0: prices from searches and a full read; cost and profit beside the
-- profession window.
JunkMateDB = nil
C_AddOns = { IsAddOnLoaded = function(name) return name == "JunkMate" and JUNKMATE_LOADED or false end,
    GetAddOnMetadata = function() return "0.0.0-test" end }
C_AuctionHouse.GetBrowseResults = function() return { { itemKey = { itemID = 2840 }, minPrice = 150 }, { itemKey = { itemID = 2840 }, minPrice = 120 } } end
Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(ns.UsualPrice(2840) == 120, "a search at the auction house notes the lowest price of each result")

-- The full read, only without JunkMate.
local asked = 0
local REPLICA = { { 1, 2000, 2842 }, { 5, 5000, 2842 }, { 1, 0, 2842 }, { 2, 900, 2589 } }
C_AuctionHouse.ReplicateItems = function() asked = asked + 1 end
C_AuctionHouse.GetNumReplicateItems = function() return #REPLICA end
C_AuctionHouse.GetReplicateItemInfo = function(i)
    local r = REPLICA[i + 1]
    return "n", 1, r[1], 1, true, 1, "", 0, 0, r[2], 0, false, nil, nil, nil, 0, r[3], true
end
JUNKMATE_LOADED = true
Fire("AUCTION_HOUSE_SHOW")
RunAfters()
check(asked == 0, "with JunkMate installed, AuctionMate leaves the full read to it")
JUNKMATE_LOADED = false
clock = clock + 86400
Fire("AUCTION_HOUSE_SHOW")
RunAfters()
check(asked == 1 and PRINTED[#PRINTED]:find("Reading auction prices", 1, true), "without JunkMate, it reads the whole auction house when it opens")
Fire("REPLICATE_ITEM_LIST_UPDATE")
Fire("REPLICATE_ITEM_LIST_UPDATE")   -- the game can say it twice: read once
RunAfters()
check(ns.scan.reading and not (ns.db.latest and ns.db.latest["Forever-Alliance"] and ns.db.latest["Forever-Alliance"][2842]), "not read before the list has stopped growing")
for _ = 1, 10 do RunAfters() end
local reads = 0
for _, line in ipairs(PRINTED) do if line:find("Auction prices read:", 1, true) then reads = reads + 1 end end
check(reads == 1 and PRINTED[#PRINTED]:find("Auction prices read: 2 items", 1, true), "and notes the lowest price each, reading once: " .. PRINTED[#PRINTED])
check(ns.db.latest["Forever-Alliance"][2842] == 1000 and not (ns.db.history["Forever-Alliance"] or {})[2842],
    "per item, not per stack, as one latest price (no day-by-day history for every item)")
SlashCmdList.AUCTIONMATE("scan")
check(asked == 1 and PRINTED[#PRINTED]:find("every 15 minutes", 1, true), "/auctionmate scan keeps to the game's 15 minutes")
Fire("AUCTION_HOUSE_CLOSED")

-- A recipe: 1 Copper Bar from 1 Copper Ore? Use a made-up one: 2 Linen
-- Cloth (2589) and 1 Coarse Thread (2320) make 1 Bolt (2996).
NAMES = { [2589] = "Linen Cloth", [2320] = "Coarse Thread", [2996] = "Bolt of Linen" }
C_Item.GetItemNameByID = function(id) return NAMES[id] end
Enum.CraftingReagentType = { Basic = 0, Modifying = 1 }
C_TradeSkillUI = { GetRecipeSchematic = function(id)
    if id ~= 77 then return nil end
    return { name = "Bolt of Linen", outputItemID = 2996, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = {
        { required = true, reagentType = 0, quantityRequired = 2, reagents = { { itemID = 2589 } } },
        { required = true, reagentType = 0, quantityRequired = 1, reagents = { { itemID = 2320 } } },
        { required = false, reagentType = 1, quantityRequired = 1, reagents = { { itemID = 9999 } } },
    } }
end }
ProfessionsFrame = CreateFrame("Frame")
ProfessionsFrame.CraftingPage = { SchematicForm = { GetRecipeInfo = function() return { recipeID = 77 } end } }
Fire("TRADE_SKILL_SHOW")
local panel = ns.CraftPanel()
local function PanelText()
    local parts = {}
    for _, f in ipairs(Frames()) do
        if rawget(f, "__text") and f.__shown and f.__text ~= "" then parts[#parts + 1] = f.__text end
    end
    return table.concat(parts, " | ")
end
local recipe = ns.SelectedRecipe()
check(recipe and recipe.out == 2996 and #recipe.reagents == 2, "the selected recipe is read, without optional reagents")
local figures = ns.CraftNumbers(recipe)
check(figures.missing[1] == "Coarse Thread" and not figures.profit, "a reagent without a price is named, and no profit is guessed")
check(panel:IsShown() and PanelText():find("No auction price yet for Coarse Thread", 1, true), "the panel says which prices are missing")
ns.db.history["Forever-Alliance"][2589] = { { math.floor(clock / 86400), 450 } }
ns.NotePrice(2320, 10)
ns.NotePrice(2996, 400)
figures = ns.RefreshCraft()
-- cost 2*450 (2589 is 450 each from the full read) + 10 = 910; sells 400*0.95 = 380
check(figures.cost == 910 and figures.sells == 380 and figures.profit == -530, "cost, what it sells for after the cut, and the profit: "
    .. tostring(figures.cost) .. " " .. tostring(figures.sells) .. " " .. tostring(figures.profit))
check(PanelText():find("Loss", 1, true) and PanelText():find("Bolt of Linen", 1, true), "a loss says so: " .. PanelText())
-- A day the result sold dearer than the lowest seen so far.
ns.db.history["Forever-Alliance"][2996] = { { math.floor(clock / 86400), 2000 } }
figures = ns.RefreshCraft()
check(figures.profit > 0 and PanelText():find("Profit", 1, true), "and a profit says so")
-- The panel looks twice a second but only works the figures out again
-- when the recipe, a price or the bags changed (or 5 seconds passed).
do
    local real, runs = ns.RefreshCraft, 0
    ns.RefreshCraft = function(...) runs = runs + 1; return real(...) end
    local tick = ns.craftWatcher.__scripts.OnUpdate
    tick(ns.craftWatcher, 0.6)
    runs = 0
    tick(ns.craftWatcher, 0.6); tick(ns.craftWatcher, 0.6)
    check(runs == 0, "nothing changed: the craft panel isn't worked out again")
    ns.NotePrice(2320, 9)
    tick(ns.craftWatcher, 0.6)
    check(runs == 1, "a new price: it is")
    Fire("BAG_UPDATE_DELAYED")
    tick(ns.craftWatcher, 0.6)
    check(runs == 2, "and when the bags change")
    for _ = 1, 10 do tick(ns.craftWatcher, 0.6) end
    check(runs == 3, "and every 5 seconds regardless")
    -- Another recipe picked in CraftingMate: on the next frame.
    local picked = 9101
    CraftingMate_Recipe = function() return picked end
    tick(ns.craftWatcher, 0.01)
    runs, picked = 0, 9102
    tick(ns.craftWatcher, 0.01)
    check(runs == 1, "another recipe in CraftingMate: its costs at once, not half a second later")
    tick(ns.craftWatcher, 0.01)
    check(runs == 1, "and not again while it stays the same")
    CraftingMate_Recipe = nil
    ns.RefreshCraft = real
end
-- Who can make it: AltGlance's holders (this realm and faction only).
do
    local realCount = C_Item.GetItemCount
    local realUnitName = UnitName
    -- 1.11.7: your own line keeps your own name, even when AltGlance knows
    -- you by your full one (it said "Benno (you)" or "Benno Oakhill (you)").
    UnitName = function(unit) if unit == "player" then return "Sylvie" end return realUnitName(unit) end
    C_Item.GetItemCount = function(id) return ({ [2589] = 2, [2320] = 0 })[id] or 0 end
    AltGlance_Holders = function(id)
        if id == 2589 then
            return { { key = "B", name = "Bank Alt", classFile = "MAGE", total = 9 }, { key = "me", name = "Sylvie Oakhill", me = true, mail = 2, total = 4 } }
        elseif id == 2320 then
            return { { key = "B", name = "Bank Alt", classFile = "MAGE", total = 1 }, { key = "C", name = "Crafter", classFile = "PALADIN", total = 3 } }
        end
        return {}
    end
    local supply = ns.CraftSupply(recipe)
    local byName = {}
    for _, char in ipairs(supply.chars) do byName[char.name] = char end
    check(byName["Bank Alt"].crafts == 1 and byName["Sylvie"].crafts == 0 and byName["Crafter"].crafts == 0,
        "each character's crafts from what they hold (2 linen and 1 thread a craft)")
    check(byName["Sylvie"].have[2589] == 4 and byName["Sylvie"].me, "you: your bags and bank now, plus mail waiting")
    check(supply.chars[1].name == "Bank Alt" and supply.together == 4, "who makes most first; all together makes 4")
    ns.RefreshCraft()
    local text = PanelText()
    check(text:find("ON YOUR CHARACTERS", 1, true) and text:find("Bank Alt", 1, true) and text:find("makes 1", 1, true)
        and text:find("Linen Cloth 9/2", 1, true) and text:find("All together", 1, true) and text:find("makes 4", 1, true)
        and text:find("Sylvie (you)", 1, true) and not text:find("Sylvie Oakhill", 1, true), "the panel lists them, what they hold, and all together: " .. text)
    -- Plan this craft here: AltGlance takes it, one craft a press.
    local planned
    AltGlance_PlanAdd = function(profession, r, n) planned = { r = r, n = n }; return 3 end
    ns.RefreshCraft()
    check(panel.plan:IsShown(), "with AltGlance, the panel offers to plan the craft here")
    check(panel.altsHelp and panel.plan.label:GetText() == "Get these from my alts: plan it here"
        and panel.shop.label:GetText() == "Buy these: add to shopping list", "the buttons say what they're for, and alts holding more lights up the plan one")
    panel.plan.__scripts.OnClick(panel.plan)
    check(planned and planned.r.name == "Bolt of Linen" and #planned.r.reagents == 2 and planned.n == 1
        and PRINTED[#PRINTED]:find("Planned Bolt of Linen x3 here", 1, true), "pressing it plans one craft, with its reagents: " .. PRINTED[#PRINTED])
    -- Alts hold nothing that helps: no plan button, and buying is "more" once you have it all.
    local realHolders = AltGlance_Holders
    AltGlance_Holders = function() return {} end
    ns.RefreshCraft()
    check(not panel.plan:IsShown() and panel.shop.label:GetText() == "Buy these: add to shopping list", "alts with none of it: no plan button")
    C_Item.GetItemCount = function(id) return 10 end
    ns.RefreshCraft()
    check(not panel.plan:IsShown() and panel.shop.label:GetText() == "Buy more: add to shopping list", "everything in hand: Buy more, no plan button")
    AltGlance_Holders = realHolders
    AltGlance_PlanAdd = nil
    ns.RefreshCraft()
    check(not panel.plan:IsShown(), "without AltGlance, no plan button")
    -- A vendor's unlimited goods: learned at the shop, priced there, kept off the auction list.
    local SHOP = { { 2320, 50, 5, -1 }, { 2589, 10, 1, 3 }, { 777, 10, 1, -1, true } }
    local realMerchant = C_MerchantFrame
    GetMerchantNumItems = function() return #SHOP end
    GetMerchantItemID = function(i) return SHOP[i][1] end
    C_MerchantFrame = { GetItemInfo = function(i) local s = SHOP[i] return { price = s[2], stackCount = s[3], numAvailable = s[4], hasExtendedCost = s[5] or false } end }
    Fire("MERCHANT_SHOW")
    check(ns.VendorSells(2320) == 10 and not ns.VendorSells(2589) and not ns.VendorSells(777), "unlimited goods for money are learned, by the one; limited stock and tokens aren't")
    local rows = ns.CraftNumbers(recipe).rows
    check(rows[2].vendor and rows[2].each == 10 and not rows[1].vendor, "the craft costs the vendor's price for it")
    local realAdd, added = ns.AddToList, {}
    ns.AddToList = function(_, id, name) added[#added + 1] = id; return { name = name } end
    local heldCount = C_Item.GetItemCount
    C_Item.GetItemCount = function() return 0 end
    ns.AddRecipeToList(recipe)
    C_Item.GetItemCount = heldCount
    check(#added == 1 and added[1] == 2589 and PRINTED[#PRINTED - 1]:find("Buy from a vendor: Coarse Thread x1.", 1, true), "only the rest goes on the list, the vendor's is named: " .. tostring(PRINTED[#PRINTED - 1]))
    ns.AddToList = realAdd
    ns.db.vendorSells, C_MerchantFrame, GetMerchantNumItems, GetMerchantItemID = nil, realMerchant, nil, nil
    if ns.db.lists then for i = #ns.db.lists, 1, -1 do if ns.db.lists[i].name == "Crafting" then table.remove(ns.db.lists, i) end end end
    AltGlance_Holders, C_Item.GetItemCount, UnitName = nil, realCount, realUnitName
end
-- Get these from my bank (1.0.11): one craft's worth (2 linen, 1 thread).
do
    local realCount, realContainer, realTicker = C_Item.GetItemCount, C_Container, C_Timer.NewTicker
    -- Bags: bag 0 has 4 slots, 1 linen in slot 1. Bank (-1): 9 linen, 3 thread.
    local SLOTS = { [0] = { { itemID = 2589, stackCount = 1 } }, [-1] = { { itemID = 2589, stackCount = 9 }, { itemID = 2320, stackCount = 3 } } }
    local SIZE = { [0] = 4, [-1] = 2 }
    local function Total(id, bank)
        local n = 0
        for bag, slots in pairs(SLOTS) do
            if bag >= 0 or bank then
                for i = 1, SIZE[bag] do if slots[i] and slots[i].itemID == id then n = n + slots[i].stackCount end end
            end
        end
        return n
    end
    C_Item.GetItemCount = function(id, bank) return Total(id, bank) end
    C_Item.GetItemMaxStackCountByID = function() return 20 end
    local hand
    C_Container = {
        GetContainerNumSlots = function(bag) return SIZE[bag] or 0 end,
        GetContainerNumFreeSlots = function() return 0, 0 end,
        GetContainerItemInfo = function(bag, slot) local i = SLOTS[bag] and SLOTS[bag][slot]; return i and { itemID = i.itemID, stackCount = i.stackCount } end,
        UseContainerItem = function(bag, slot)
            local i = SLOTS[bag][slot]; SLOTS[bag][slot] = nil
            for s = 1, 4 do if not SLOTS[0][s] then SLOTS[0][s] = i; return end end
        end,
        SplitContainerItem = function(bag, slot, n) local i = SLOTS[bag][slot]; i.stackCount = i.stackCount - n; hand = { itemID = i.itemID, stackCount = n } end,
        PickupContainerItem = function(bag, slot)
            local there = SLOTS[bag][slot]
            if there then there.stackCount = there.stackCount + hand.stackCount else SLOTS[bag][slot] = hand end
            hand = nil
        end,
    }
    local ticks
    C_Timer.NewTicker = function(_, fn) local t = { fn = fn, Cancel = function(self) self.off = true end }; ticks = t; return t end
    local function Run() for _ = 1, 20 do if not ticks or ticks.off then return end; ticks.fn(ticks) end end
    local plan, enough = ns.BankFetchPlan(recipe)
    check(#plan == 2 and plan[1].take == 1 and plan[2].take == 1 and enough,
        "the bags are 1 linen and 1 thread short of a craft, and the bank has both")
    ns.RefreshCraft()
    check(panel.bank:IsShown() and panel.bank.label:GetText() == "Get these from my bank: all of them", "the panel offers to get them from the bank, and says it has all of them")
    do
        local real = ns.BankFetchPlan
        ns.BankFetchPlan = function(...) return real(...), false end
        ns.RefreshCraft()
        check(panel.bank.label:GetText() == "Get these from my bank: some of them", "or only some, in words and not just by color")
        ns.BankFetchPlan = real
        ns.RefreshCraft()
    end
    check(ns.db.recipes and ns.db.recipes[1].name == recipe.name, "a recipe looked at is remembered for the bank")
    panel.bank.__scripts.OnClick(panel.bank)
    check(ns.db.recipes[1].asked and Total(2589, false) == 1
        and PRINTED[#PRINTED]:find("on AuctionMate's list beside your bank", 1, true), "away from the bank, it's marked for the bank's list, nothing moves: " .. PRINTED[#PRINTED])
    check(panel.done:IsShown() and panel.done:GetText() == "On the list for your next bank visit", "said: noted for the bank: " .. tostring(panel.done:GetText()))
    ns.db.recipes[#ns.db.recipes + 1] = { name = "Other Thing", reagents = { { id = 9999, n = 1 } }, seen = 1 }
    ns.BankOpenChanged(true)
    local timers = AFTERS; AFTERS = {}
    for _, fn in ipairs(timers) do fn() end
    local bp = ns.BankRecipesPanel()
    check(bp and bp:IsShown() and bp.rows[1].recipe.name == recipe.name and not bp.rows[2]:IsShown() and Total(2589, false) == 1,
        "opening the bank shows the list, the asked-for recipe first, and takes nothing by itself")
    check(rawget(bp, "SmartNavigationCloseHandler") == nil, "the list doesn't take the controller from the bank window")
    check(bp.rows[1].name:GetText():find("you asked for this", 1, true) and bp.rows[1].detail:GetText():find("(bank 9)", 1, true),
        "each row says what it takes and what the bank has: " .. tostring(bp.rows[1].detail:GetText()))
    check(bp.rows[2].recipe == nil, "a recipe the bank can't help with isn't listed")
    bp.rows[1].__scripts.OnClick(bp.rows[1])
    Run()
    check(Total(2589, false) == 2 and Total(2320, false) == 1 and Total(2589, true) == 10 and not ns.db.recipes[1].asked
        and PRINTED[#PRINTED]:find("Took out of the bank", 1, true), "pressing a recipe there takes just what's short: " .. PRINTED[#PRINTED])
    plan = ns.BankFetchPlan(recipe)
    check(#plan == 2 and plan[1].take == 2 and plan[2].take == 1, "pressing again would get the next craft's worth")
    panel.bank.__scripts.OnClick(panel.bank)
    Run()
    check(Total(2589, false) == 4 and Total(2320, false) == 2, "and at the bank it happens straight away")
    check(panel.done:GetText() == "Taken out of the bank", "said: what came out of the bank: " .. tostring(panel.done:GetText()))
    -- BagMate's Recipes tab: the same list, through AuctionMate's API.
    local got = AuctionMate_BankRecipes()
    check(#got == 1 and got[1].name == recipe.name and #got[1].takes == 2 and got[1].takes[1].take == 2,
        "BagMate gets the useful recipes, each with what it takes from the bank")
    local done
    BagMate_RecipesDone = function(text) done = text end
    check(AuctionMate_TakeBankRecipe(recipe.name) == true and AuctionMate_BankRecipesBusy(), "and can take one craft's worth")
    Run()
    check(Total(2589, false) == 6 and done and done:find("Took out of the bank", 1, true) and not AuctionMate_BankRecipesBusy(),
        "BagMate hears when it's done: " .. tostring(done))
    check(select(2, AuctionMate_TakeBankRecipe("No Such Thing")) ~= nil, "an unknown recipe says why")
    BagMate_ShowsRecipes = function() return true end
    bp:Hide()
    ns.ShowBankRecipes(true)
    check(not bp:IsShown(), "with BagMate's bank window showing its Recipes tab, no list beside the bank")
    BagMate_ShowsRecipes, BagMate_RecipesDone = nil, nil
    ns.BankOpenChanged(false)
    check(not bp:IsShown(), "closing the bank hides the list")
    ns.db.recipes = nil
    SLOTS[-1] = {}
    ns.RefreshCraft()
    check(not panel.bank:IsShown(), "with nothing useful in the bank, no button")
    -- A few words under the buttons when a press worked (1.23.0).
    do
        local savedLists, savedIndex = ns.db.lists, ns.db.listIndex
        ns.db.lists, ns.db.listIndex = nil, nil
        panel.shop.__scripts.OnClick(panel.shop)
        check(panel.done:IsShown() and panel.done:GetText() == "Added to Crafting", "said: what went where: " .. tostring(panel.done:GetText()))
        panel.shop.__scripts.OnClick(panel.shop)
        check(panel.done:GetText() == "Added to Crafting (x2)", "said: pressing again counts along: " .. tostring(panel.done:GetText()))
        local dock = CreateFrame("Frame"); dock.GetHeight = function() return 60 end
        local realDock = CraftingMate_Dock
        CraftingMate_Dock = function() return dock end
        ns.RefreshCraft()
        check(not panel.done:IsShown() and panel.shop.label:GetText() == "Added to Crafting (x2)", "said: no room below, so on the button")
        dock.GetHeight = function() return 2000 end
        ns.RefreshCraft()
        check(panel.done:IsShown() and panel.shop.label:GetText():find("add to shopping list", 1, true), "said: with room, below, and the button keeps its own words")
        CraftingMate_Dock = realDock
        local realPlan, planned = AltGlance_PlanAdd, 0
        AltGlance_PlanAdd = function() planned = planned + 1; return planned end
        ns.PlanRecipe(recipe)
        check(panel.done:GetText() == "Planned for your alts", "said: planned for your alts")
        ns.PlanRecipe(recipe)
        check(panel.done:GetText() == "Planned for your alts (x2)", "said: and how many")
        AltGlance_PlanAdd = function() return nil end
        ns.PlanRecipe(recipe)
        check(panel.done:GetText() == "AltGlance couldn't plan this one", "said: when it couldn't be planned")
        AltGlance_PlanAdd = realPlan
        local realSelected = ns.SelectedRecipe
        ns.SelectedRecipe = function() return { name = "Something Else", out = recipe.out, made = 1, reagents = recipe.reagents } end
        ns.RefreshCraft()
        check(not panel.done:IsShown(), "said: gone with another recipe")
        ns.SelectedRecipe = realSelected
        ns.RefreshCraft()
        check(not panel.done:IsShown(), "said: and it doesn't come back")
        ns.db.lists, ns.db.listIndex = savedLists, savedIndex
    end
    C_Item.GetItemCount, C_Container, C_Timer.NewTicker = realCount, realContainer, realTicker
    C_Item.GetItemMaxStackCountByID = nil
    ns.RefreshCraft()
end
-- CraftingMate closed but the game's window is still up, kept unseen: the
-- panel mustn't float beside it on its own.
do
    ns.RefreshCraft()
    local before = panel:IsShown()
    CraftingMate_GameHidden = function() return true end
    ns.RefreshCraft()
    check(before and not panel:IsShown(), "beside a profession window CraftingMate keeps unseen, no panel")
    CraftingMate_GameHidden = nil
    ns.RefreshCraft()
end
-- The panel sits clear of what sticks out of the profession window (its tabs).
do
    local win = CreateFrame("Frame")
    win.GetLeft = function() return 100 end
    win.GetRight = function() return 700 end
    local tabs = CreateFrame("Frame")
    tabs.GetLeft = function() return 690 end
    tabs.GetRight = function() return 760 end
    local far = CreateFrame("Frame")
    far.GetLeft = function() return 1500 end
    far.GetRight = function() return 1600 end
    win.GetChildren = function() return tabs, far end
    local outLeft, outRight = ns.CraftOverhang(win)
    check(outRight == 60 and outLeft == 0, "the profession tabs past the window's edge are allowed for (" .. outRight .. "), something far off isn't over 120")
end
-- AuctionMate_AddShopping, for AltGlance's craft plan card.
check(AuctionMate_AddShopping({ { id = 2589, name = "Linen Cloth", n = 4 } }, "Craft plan") and ns.FindList("Craft plan")
    and ns.FindList("Craft plan").items[1].want == 4, "AltGlance can put what's missing on a Craft plan shopping list")
do local _, index = ns.FindList("Craft plan"); table.remove(ns.db.lists, index); ns.db.listIndex = nil end
SlashCmdList.AUCTIONMATE("craft")
ns.RefreshCraft()
check(not panel:IsShown(), "/auctionmate craft turns it off")
SlashCmdList.AUCTIONMATE("craft")
Fire("TRADE_SKILL_CLOSE")
check(not panel:IsShown(), "closing the profession window hides it")
Auctionator = {}
Fire("TRADE_SKILL_SHOW")
check(not panel:IsShown(), "with Auctionator installed, the panel stays away too")
Auctionator = nil
Fire("TRADE_SKILL_CLOSE")

-- The older profession window.
C_TradeSkillUI, ProfessionsFrame = nil, nil
GetTradeSkillSelectionIndex = function() return 3 end
GetTradeSkillInfo = function() return "Bolt of Linen" end
GetTradeSkillItemLink = function() return "|Hitem:2996::|h[Bolt of Linen]|h" end
GetTradeSkillNumMade = function() return 1, 1 end
GetTradeSkillNumReagents = function() return 2 end
GetTradeSkillReagentInfo = function(_, i) return "x", nil, i == 1 and 2 or 1 end
GetTradeSkillReagentItemLink = function(_, i) return i == 1 and "|Hitem:2589::|h[Linen Cloth]|h" or "|Hitem:2320::|h[Coarse Thread]|h" end
recipe = ns.SelectedRecipe()
check(recipe and recipe.out == 2996 and recipe.reagents[1].id == 2589 and recipe.reagents[1].n == 2, "the older profession window is read too")

-- 1.0.7: the level an item needs, for the Buy results' Level column.
do
    local saved = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(id)
        if id == 15 then return "Edged Bastard Sword", "link", 2, 20, 15 end
        if id == 16 then return nil end
        return "Linen Cloth", "link", 1, 5, 0
    end
    check(ns.H.NeedsLevel(15) == 15, "a sword that needs level 15 says 15")
    check(ns.H.NeedsLevel(2589) == nil and ns.H.NeedsLevel(16) == nil and ns.H.NeedsLevel(nil) == nil,
        "nothing is shown for an item anyone can use, or one the game hasn't loaded")
    C_Item.GetItemInfo = saved
end

-- 1.0.9: which of your characters can use a piece of gear.
do
    local G = function(classID, sub, minLevel, equipLoc) return { classID = classID, subclassID = sub, minLevel = minLevel, equipLoc = equipLoc or "INVTYPE_CHEST" } end
    check(ns.GearLevelFor(G(4, 3, 10), "PALADIN") == 10 and ns.GearLevelFor(G(4, 4, 10), "PALADIN") == 40
        and ns.GearLevelFor(G(4, 4, 10), "MAGE") == nil and ns.GearLevelFor(G(4, 1, 10), "WARRIOR") == 10,
        "armor: mail now for a paladin, plate from 40, never plate for a mage, cloth for anyone")
    check(ns.GearLevelFor(G(2, 8, 15, "INVTYPE_2HWEAPON"), "PALADIN") == 15 and ns.GearLevelFor(G(2, 8, 15, "INVTYPE_2HWEAPON"), "ROGUE") == nil,
        "weapons: two-handed swords for a paladin, not a rogue")
    check(ns.GearLevelFor(G(4, 6, 5, "INVTYPE_SHIELD"), "PRIEST") == nil and ns.GearLevelFor(G(4, 7, 5, "INVTYPE_RELIC"), "PALADIN") == 5,
        "shields and librams only for those who can")
    local savedInfo, savedAlts = C_Item.GetItemInfo, AltGlanceDB
    local savedGUID, savedLevel, savedClass, savedName = UnitGUID, UnitLevel, UnitClass, UnitName
    UnitGUID = function() return "Player-11-0001" end
    UnitLevel = function() return 10 end
    UnitClass = function() return "Warlock", "WARLOCK" end
    UnitName = function() return "Sylvie" end
    ns.db.chars = nil
    ns.RecordCharacter()
    AltGlanceDB = { chars = {
        ["Player-11-0002"] = { name = "Bertha", classFile = "PALADIN", level = 14, faction = UnitFactionGroup("player") },
        ["Player-11-0003"] = { name = "Tankie", classFile = "WARRIOR", level = 8, faction = UnitFactionGroup("player") },
        ["Player-99-0004"] = { name = "Elsewhere", classFile = "PALADIN", level = 60 },
    } }
    C_Item.GetItemInfo = function(id)
        if id == 1 then return "Edged Bastard Sword", "link", 2, 20, 12, "Weapon", "Two-Handed Swords", 1, "INVTYPE_2HWEAPON", 0, 0, 2, 8 end
        if id == 2 then return "Linen Cloth", "link", 1, 5, 0, "Trade Goods", "Cloth", 20, "", 0, 0, 7, 5 end
        if id == 3 then return "Silk Robe", "link", 2, 20, 12, "Armor", "Cloth", 1, "INVTYPE_ROBE", 0, 0, 4, 1 end
    end
    local function Text(lines) local t = {} for _, l in ipairs(lines or {}) do t[#t + 1] = l[1] end return table.concat(t, " / ") end
    local lines = ns.UsableByLines(1)
    check(lines and lines[1][1] == "Usable by: Bertha" and Text(lines):find("Later: Tankie at 12", 1, true)
        and Text(lines):find("Log in once to compare: Bertha", 1, true),
        "a two-hander: usable by the paladin now, the warrior once level 12, not you (a warlock): " .. tostring(lines and lines[1][1]))
    check(ns.UsableByLines(2) == nil, "nothing is added for things that aren't gear")
    lines = ns.UsableByLines(3)
    check(lines and lines[1][1] == "Usable by: Bertha" and Text(lines):find("Later: you at 12, Tankie at 12", 1, true),
        "cloth: you first, characters on another realm are left out")
    RAID_CLASS_COLORS = { PALADIN = { colorStr = "fff58cba" }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
    lines = ns.UsableByLines(1)
    check(lines[1][1] == "Usable by: |cfff58cbaBertha|r" and Text(lines):find("Later: |cffc79c6eTankie|r at 12", 1, true),
        "names are in their class colors: " .. Text(lines))
    RAID_CLASS_COLORS = nil
    -- What it would change for each character, against what they wear.
    local STATS = {
        ["item:1"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 12.6, ITEM_MOD_STAMINA_SHORT = 6 },
        ["worn:2h"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 9.5, ITEM_MOD_STRENGTH_SHORT = 2 },
        ["worn:mh"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 5 }, ["worn:oh"] = { RESISTANCE0_NAME = 300, ITEM_MOD_STAMINA_SHORT = 3 },
        ["ring:new"] = { ITEM_MOD_STAMINA_SHORT = 5 }, ["ring:a"] = { ITEM_MOD_STAMINA_SHORT = 7 }, ["ring:b"] = { ITEM_MOD_STAMINA_SHORT = 2 },
    }
    local savedStats = C_Item.GetItemStats
    C_Item.GetItemStats = function(link) return STATS[link] end
    AltGlanceDB.chars["Player-11-0002"].gear = { [16] = "worn:2h" }   -- read from AltGlance it has no gear: AuctionMate's own record has
    ns.db.chars["Player-11-0002"] = { name = "Bertha", classFile = "PALADIN", level = 14, faction = UnitFactionGroup("player"), gear = { [16] = "worn:2h" } }
    lines = ns.UsableByLines(1)
    check(lines[2][1] == " Bertha" and lines[2].right[1] == "Better" and lines[2].right[3] == 1
        and lines[3][1] == "    |cff66ff66+3.1 damage per second|r, |cffff6666-2 Strength|r, |cff66ff66+6 Stamina|r"
        and not Text(lines):find("Log in once", 1, true),
        "each character on a line of their own with a verdict, the stats below: gains green, losses red, what matters to a paladin first: " .. Text(lines))
    -- What it replaces, small changes folded away, a stat named twice counted once.
    STATS["[Militia Dagger]"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 2, ITEM_MOD_STAMINA_SHORT = 1, RESISTANCE5_NAME = 1, ITEM_MOD_SHADOW_RESISTANCE_SHORT = 1 }
    STATS["sword:spirit"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 5.4, ITEM_MOD_SPIRIT_SHORT = 5 }
    _G.RESISTANCE5_NAME, _G.ITEM_MOD_SHADOW_RESISTANCE_SHORT = "Shadow Resistance", "Shadow Resistance"
    local result = ns.GearCompare("sword:spirit", "INVTYPE_2HWEAPON", { [16] = "[Militia Dagger]" }, "PRIEST")
    check(result.verdict == "better" and result.instead == "Militia Dagger" and result.small == 1 and #result.stats == 3
        and result.stats[1].text == "+3.4 damage per second" and result.stats[2].text == "+5 Spirit" and result.stats[3].text == "-1 Stamina",
        "damage first, then what a priest cares about; the shadow resistance named twice is one small change: " .. ns.CompareText(result))
    check(ns.CompareText(result):find("(+1 small change)", 1, true) ~= nil, "small changes are counted in gray")
    STATS["worse:one"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 1 }
    check(ns.GearCompare("worse:one", "INVTYPE_2HWEAPON", { [16] = "[Militia Dagger]" }, "WARRIOR").verdict == "worse", "less of everything that matters is worse")
    STATS["mixed:one"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 2, ITEM_MOD_INTELLECT_SHORT = 1, ITEM_MOD_STAMINA_SHORT = 0 }
    STATS["[Staff]"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 2, ITEM_MOD_STAMINA_SHORT = 1 }
    check(ns.GearCompare("mixed:one", "INVTYPE_2HWEAPON", { [16] = "[Staff]" }, "MAGE").verdict == "same", "a little up, a little down: about the same")
    check(ns.GearCompare("mixed:one", "INVTYPE_2HWEAPON", {}, "MAGE").empty, "an empty slot: better, it fills it")
    ns.db.chars["Player-11-0002"].gear = { [16] = "[Militia Dagger]" }
    lines = ns.UsableByLines(1, "sword:spirit")
    check(Text(lines):find("    instead of Militia Dagger", 1, true), "it says what it would replace: " .. Text(lines))
    ns.ForgetBetter()
    local better = ns.BetterFor(1, "sword:spirit")
    check(better and better[1] == "Bertha", "the auction list knows who it's better for")
    STATS["sword:spirit"] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 0.5 }
    check(ns.BetterFor(1, "sword:spirit")[1] == "Bertha", "kept a little, rows are drawn often")
    ns.ForgetBetter()
    check(ns.BetterFor(1, "sword:spirit") == nil, "worse for everyone: no mark")
    ns.db.chars["Player-11-0002"].gear = { [16] = "worn:2h" }
    ns.db.chars["Player-11-0002"].gear = { [16] = "worn:mh", [17] = "worn:oh" }
    local text, r, g = ns.GearChange("item:1", "INVTYPE_2HWEAPON", ns.db.chars["Player-11-0002"].gear)
    check(text == "+7.6 damage per second, +3 Stamina, -300 Armor" and r == 1 and g == 0.82, "a two-hander counts against both hands, mixed is yellow: " .. tostring(text))
    check(ns.GearChange("ring:new", "INVTYPE_FINGER", { [11] = "ring:a", [12] = "ring:b" }) == "+3 Stamina", "a ring is weighed against the weaker ring worn")
    check(ns.GearChange("ring:new", "INVTYPE_FINGER", { [11] = "ring:a" }) == "fills an empty slot", "or fills an empty one")
    check(ns.GearChange("item:9", "INVTYPE_FINGER", { [11] = "ring:a" }) == nil, "an item the game hasn't loaded says nothing")
    C_Item.GetItemStats = savedStats
    ns.db.chars["Player-11-0002"] = nil
    AltGlanceDB = nil
    check(ns.UsableByLines(1) == nil, "with only this character known, no line")
    do
        local chars, glance, guid = ns.db.chars, AltGlanceDB, UnitGUID("player")
        local server = guid:match("^Player%-(%d+)%-")
        local gone = "Player-" .. server .. "-0DEAD001"
        local function Names()
            local names = {}
            for _, char in ipairs(ns.MyCharacters()) do names[char.name] = true end
            return names
        end
        ns.db.chars = { [gone] = { name = "Oldie", classFile = "WARRIOR", level = 11, seen = 100 } }
        AltGlanceDB = { chars = {}, forgotten = {} }
        check(Names().Oldie, "a character of yours is listed")
        AltGlanceDB.forgotten[gone] = 200
        check(not Names().Oldie, "deleted and forgotten in AltGlance: not listed any more")
        ns.db.chars[gone].seen = 300
        check(Names().Oldie, "played again since: listed again")
        ns.db.chars, AltGlanceDB = chars, glance
    end
    C_Item.GetItemInfo, AltGlanceDB = savedInfo, savedAlts
    UnitGUID, UnitLevel, UnitClass, UnitName = savedGUID, savedLevel, savedClass, savedName
    ns.db.chars = nil
end

-- 1.0.12: full links for the browse list's tooltips.
do
    ns.db.linkByName = nil
    local link = "|cnIQ2:|Hitem:9784::::::::19:1486:::1:12723::::::|h[Raider's Boots of the Gorilla]|h|r"
    ns.H.RememberLink(link)
    check(ns.H.KnownLink("Raider's Boots of the Gorilla", 9784) == link, "an auction's full link is remembered by name")
    check(ns.H.KnownLink("Raider's Boots of the Gorilla", 1234) == nil and ns.H.KnownLink("Raider's Boots of the Bear", 9784) == nil,
        "but only for that item and that name")
    AltGlanceDB = { itemLinks = { [9785] = "|Hitem:9785::::::::19:1486:::1:12700::::::|h[Raider's Belt of the Bear]|h" } }
    check(ns.H.KnownLink("Raider's Belt of the Bear", 9785) ~= nil, "one your characters have counts too (AltGlance)")
    AltGlanceDB = nil
    ns.db.linkByName = nil
end

-- 0.3.0: shopping lists.
BAG = { [2589] = 3 }
C_Item.GetItemCount = function(id) return BAG[id] or 0 end
local id, name = ns.ParseItem("|cffffffff|Hitem:2320::::::::|h[Coarse Thread]|h|r")
check(id == 2320 and name == "Coarse Thread", "a shift-clicked link gives the item and its name")
check(select(2, ns.ParseItem("  Copper Ore ")) == "Copper Ore" and ns.ParseItem("   ") == nil, "a typed name works too; nothing typed adds nothing")
C_Item.GetItemInfoInstant = function(n) if n == "Copper Ore" then return 2770 end end
BAG[2770] = 2
local typed = { name = "Copper Ore", want = 5 }
check(ns.HaveCount(typed) == 2 and typed.id == 2770, "a typed name finds its item, so its count and price work")
C_Item.GetItemInfoInstant = nil
BAG[2770] = nil

-- From the crafting panel (the older profession window is still faked).
local held = BAG[2589]
local function Want(list, id) for _, item in ipairs(list.items) do if item.id == id then return item.want end end return 0 end
local list = ns.AddRecipeToList(ns.SelectedRecipe())
check(list and list.name == "Crafting" and #list.items == 1 and Want(list, 2320) == 1, "short: the crafting panel adds only what the bags are short of (3 Linen Cloth held, 2 needed)")
ns.AddRecipeToList(ns.SelectedRecipe())
check(#list.items == 2 and Want(list, 2589) == 4 and Want(list, 2320) == 2, "short: pressing again is for one more craft, and now the cloth runs short too")
do
    local recipe, real = ns.SelectedRecipe(), ns.db.lists
    local saved, index = ns.db.lists, ns.db.listIndex
    local realSells = ns.VendorSells
    -- Clams: 6 held, 1 needed; the water comes from a vendor.
    local clams = { name = "Clams", made = 1, reagents = { { id = 9001, n = 1 }, { id = 9002, n = 1 } } }
    ns.VendorSells = function(id) return id == 9002 and 5 or nil end
    local function Fresh(items) ns.db.lists = { { name = "List 1", items = items or {} } }; ns.db.listIndex = 1; return ns.db.lists[1] end
    BAG[9001], BAG[9002] = 6, 0
    local l = Fresh()
    check(ns.AddRecipeToList(clams) == nil and #l.items == 0, "short: 6 held and 1 needed adds nothing")
    for _ = 1, 5 do ns.AddRecipeToList(clams) end
    check(#l.items == 0, "short: nor for 6 crafts")
    ns.AddRecipeToList(clams)
    check(Want(l, 9001) == 7 and ns.StillNeeded(l.items[1]) == 1, "short: the 7th press puts on the one that's missing")
    -- In the bank instead (Tidy up put them there): still yours.
    l = Fresh()
    local realCount = C_Item.GetItemCount
    C_Item.GetItemCount = function(id, bank) if id == 9001 then return bank and 6 or 0 end return 0 end
    check(ns.AddRecipeToList(clams) == nil and #l.items == 0, "short: 6 in the bank adds nothing either")
    local item = { id = 9001, name = "Clam", want = 1 }
    check(math.min(item.want, ns.HaveCount(item)) == 1 and ns.HaveInBank(item) == 6, "short: and a list counts them")
    C_Item.GetItemCount = realCount
    -- Something else on the list wants the same thing: on top of it.
    l = Fresh({ { id = 9001, name = "Clam", want = 6 } })
    ns.AddRecipeToList(clams)
    check(Want(l, 9001) == 7, "short: what the list wants for something else isn't counted twice")
    -- Everything in hand for 2: Buy more is for a third.
    BAG[9001], BAG[9002] = 2, 2
    ns.VendorSells = function() return nil end
    l = Fresh()
    ns.AddRecipeToList(clams)
    check(Want(l, 9001) == 3 and Want(l, 9002) == 3 and ns.StillNeeded(l.items[1]) == 1, "short: with enough for 2, Buy more is one more of each")
    -- Bought: a press after that is for one more again, not for old presses.
    BAG[9001], BAG[9002] = 3, 3
    ns.AddRecipeToList(clams)
    check(Want(l, 9001) == 4 and Want(l, 9002) == 4, "short: after buying them, one more again")
    -- Taken off the list by hand: the next press starts over.
    l.items = {}
    BAG[9001], BAG[9002] = 0, 0
    ns.AddRecipeToList(clams)
    check(Want(l, 9001) == 1, "short: taken off by hand, it starts over at 1")
    BAG[9001], BAG[9002], ns.VendorSells = nil, nil, realSells
    ns.db.lists, ns.db.listIndex = saved, index
end
list.items[1], list.items[2] = list.items[2], list.items[1]   -- the cloth first, for what follows
local need, cost = ns.StillNeeded(list.items[1])
check(need == 1 and cost == 450, "bags count: 3 of 4 Linen Cloth means 1 still to buy, at its usual price")

-- At the auction house: the panel opens, and Search uses the game's own search.
local searched
AuctionHouseFrame.SearchBar = { SearchBox = { SetText = function(_, text) searched = text end }, StartSearch = function() end }
AuctionHouseFrame:Show()
Fire("AUCTION_HOUSE_SHOW")
local shop = ns.ShoppingPanel()
check(shop and shop:IsShown(), "the shopping lists open with the auction house")
shop.__scripts.OnShow(shop)
local function ShopText()
    local parts = {}
    for _, f in ipairs(Frames()) do
        if rawget(f, "__text") and f.__shown and f.__text ~= "" then parts[#parts + 1] = f.__text end
    end
    return table.concat(parts, " | ")
end
check(ShopText():find("Still to buy: 2 items", 1, true) and ShopText():find("3/4", 1, true), "it shows how many you have of how many wanted, and what's still to buy: " .. ShopText())
local item = ns.SearchNext()
check(item and item.name == "Linen Cloth" and searched == "Linen Cloth", "Search next searches for the first thing still needed")
ns.SearchNext()
check(searched == "Coarse Thread", "and then the next")
-- With the controller UI on, the game's own window is never touched: only
-- the question is sent, and the game shows the answer.
do
    local realUtil, realAH, realResults = InputUtil, C_AuctionHouse, AuctionHouseFrame.BrowseResultsFrame
    local asked, ready, touched, visible = {}, true, 0, true
    InputUtil = { IsGamepadUIEnabled = function() return true end }
    C_AuctionHouse = setmetatable({
        IsThrottledMessageSystemReady = function() return ready end,
        SendBrowseQuery = function(query) asked[#asked + 1] = query.searchString end,
    }, { __index = realAH })
    AuctionHouseFrame.BrowseResultsFrame = { IsVisible = function() return visible end }
    local realMode, realTabs, realStart = AuctionHouseFrame.SetDisplayMode, AuctionHouseFrameDisplayMode, AuctionHouseFrame.SearchBar.StartSearch
    AuctionHouseFrameDisplayMode = { Buy = {} }
    AuctionHouseFrame.SetDisplayMode = function() touched = touched + 1 end
    AuctionHouseFrame.SearchBar.StartSearch = function() touched = touched + 1 end
    searched = nil
    local said = #PRINTED
    local first = ns.SearchNext()
    check(first and asked[1] == first.name and touched == 0 and searched == nil,
        "with a controller, a search leaves the game's window alone and only asks the auction house")
    check(#PRINTED == said, "and says nothing when the results are in view")
    visible = false
    ns.SearchFor(first)
    check(PRINTED[#PRINTED]:find("open the game's Buy tab to see it", 1, true), "with another tab showing, it says where the results are: " .. PRINTED[#PRINTED])
    visible, ready = true, false
    local count = #asked
    local busy = ns.SearchNext()
    check(#asked == count and PRINTED[#PRINTED]:find("still busy", 1, true), "a busy auction house isn't asked, and it says so")
    ready = true
    local again = ns.SearchNext()
    check(again == busy and asked[#asked] == busy.name, "and the next press asks for the same thing, not the one after")
    AuctionHouseFrame.SetDisplayMode, AuctionHouseFrameDisplayMode, AuctionHouseFrame.SearchBar.StartSearch = realMode, realTabs, realStart
    InputUtil, C_AuctionHouse, AuctionHouseFrame.BrowseResultsFrame = realUtil, realAH, realResults
end
BAG[2589], BAG[2320] = 9, 9
check(ns.SearchNext() == nil and PRINTED[#PRINTED]:find("You have everything on Crafting", 1, true), "with everything in your bags, it says so")

-- Typing a name in the box and pressing Enter.
local box = AuctionMateShoppingAdd
box.__text = "Copper Ore"
box.__scripts.OnEnterPressed(box)
check(#list.items == 3 and list.items[3].name == "Copper Ore" and not list.items[3].id, "a typed name goes on the list")
ns.RemoveFromList(list, 3)
check(#list.items == 2, "x takes it off")

-- A second list, and deleting one takes two presses.
AuctionMateShoppingNew.__text = "Herbs"
AuctionMateShoppingNew.__scripts.OnEnterPressed(AuctionMateShoppingNew)
check(ns.CurrentList().name == "Herbs" and #ns.db.lists == 2, "New list makes another and shows it")
check(not ns.PressDeleteList() and #ns.db.lists == 2, "Delete list asks first")
check(ns.PressDeleteList() and #ns.db.lists == 1 and ns.CurrentList().name == "Crafting", "and deletes on the second press")
clock = clock + 60
ns.PressDeleteList()
clock = clock + 10
RunAfters()
check(not ns.PressDeleteList() and #ns.db.lists == 1, "a second press long after the first asks again")

Fire("AUCTION_HOUSE_CLOSED")
check(not shop:IsShown(), "closing the auction house closes the lists")
SlashCmdList.AUCTIONMATE("lists")
check(shop:IsShown(), "/auctionmate lists opens them anywhere")

-- 0.4.0: your auctions and the undercut check.
Enum.AuctionStatus = { Active = 0, Sold = 1 }
local OWNED = {
    { auctionID = 11, itemKey = { itemID = 2589 }, itemLink = "|Hitem:2589::|h[Linen Cloth]|h", quantity = 20, buyoutAmount = 100, status = 0 },
    { auctionID = 12, itemKey = { itemID = 2320 }, itemLink = "|Hitem:2320::|h[Coarse Thread]|h", quantity = 5, buyoutAmount = 30, status = 0 },
    { auctionID = 13, itemKey = { itemID = 4306 }, itemLink = "|Hitem:4306::|h[Silk Cloth]|h", quantity = 1, buyoutAmount = 500, status = 0 },
    { auctionID = 14, itemKey = { itemID = 2996 }, itemLink = "|Hitem:2996::|h[Bolt of Linen]|h", quantity = 1, buyoutAmount = 900, status = 1 },
}
local SEARCHED, CANCELLED, READY = {}, {}, true
C_AuctionHouse.QueryOwnedAuctions = function() end
C_AuctionHouse.GetNumOwnedAuctions = function() return #OWNED end
C_AuctionHouse.GetOwnedAuctionInfo = function(i) return OWNED[i] end
C_AuctionHouse.SendSearchQuery = function(itemKey) SEARCHED[#SEARCHED + 1] = itemKey.itemID end
C_AuctionHouse.IsThrottledMessageSystemReady = function() return READY end
C_AuctionHouse.GetCancelCost = function() return 40 end
C_AuctionHouse.CancelAuction = function(id) CANCELLED[#CANCELLED + 1] = id end
LISTINGS[2589] = { { unitPrice = 90, quantity = 10 }, { unitPrice = 100, quantity = 20, containsOwnerItem = true } }
LISTINGS[2320] = { { unitPrice = 30, quantity = 5, containsOwnerItem = true }, { unitPrice = 45, quantity = 3 } }
LISTINGS[4306] = { { unitPrice = 500, quantity = 1, containsOwnerItem = true } }

ns.db.amTab = "mine"   -- the tab last used
AuctionHouseFrame:Show()
Fire("AUCTION_HOUSE_SHOW")
local mine = ns.MinePanel()
check(mine and mine:IsShown(), "Your auctions opens with the auction house when it was the tab last used")
check(ns.CheckAuctions(), "Check starts looking")
check(#SEARCHED == 1 and SEARCHED[1] == 2589, "one search at a time, and none for what has sold")
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
check(#SEARCHED == 2 and SEARCHED[2] == 2320, "the next search goes once the first is answered")
READY = false
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2320)
check(#SEARCHED == 2, "and waits while the game isn't ready for another")
READY = true
mine.__scripts.OnUpdate(mine, 1)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 4306)
local function Find(id) for _, a in ipairs(ns.ReadOwned()) do if a.itemID == id then return a end end end
local state, by = ns.AuctionState(Find(2589))
check(state == "undercut" and by == 10, "an auction with a cheaper one not yours is undercut, and by how much")
check(ns.AuctionState(Find(2320)) == "lowest", "yours the cheapest: still the lowest")
check(ns.AuctionState(Find(4306)) == "alone", "only yours up: says so")
check(ns.AuctionState(Find(2996)) == "sold", "a sold one says sold")
local function MineText()
    local parts = {}
    for _, f in ipairs(Frames()) do
        if rawget(f, "__text") and f.__shown and f.__text ~= "" then parts[#parts + 1] = f.__text end
    end
    return table.concat(parts, " | ")
end
check(MineText():find("1 undercut.", 1, true) and MineText():find("under by", 1, true), "the panel says how many are undercut")

-- Cancelling: twice.
local linen = Find(2589)
check(not ns.PressCancel(linen) and #CANCELLED == 0, "Cancel asks first")
check(MineText():find("Sure? Costs", 1, true), "saying what the lost deposit costs")
check(ns.PressCancel(linen) and CANCELLED[1] == 11, "and cancels on the second press")

-- A look-up the game never answers doesn't hang the check.
LISTINGS[2589] = {}
ns.CheckAuctions()
clock = clock + 10
mine.__scripts.OnUpdate(mine, 1)
check(ns.AuctionState(Find(2589)) == "checking" and SEARCHED[#SEARCHED] == 2320, "an unanswered look-up goes to the back and the next one goes")
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2320)
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 4306)
check(SEARCHED[#SEARCHED] == 2589, "then it is asked once more")
clock = clock + 10
mine.__scripts.OnUpdate(mine, 1)
check(ns.AuctionState(Find(2589)) == "unknown", "and given up after that")
do
    -- Details not loaded: waited for, not asked too soon.
    local realInfo, loaded = C_AuctionHouse.GetItemKeyInfo, false
    C_AuctionHouse.GetItemKeyInfo = function(key) return (loaded or key.itemID ~= 2589) and { itemName = "Linen Cloth" } or nil end
    local count = #SEARCHED
    ns.CheckAuctions()
    check(#SEARCHED == count, "a look-up waits for the item's details")
    loaded = true
    Fire("ITEM_KEY_ITEM_INFO_RECEIVED", 2589)
    check(#SEARCHED == count + 1 and SEARCHED[#SEARCHED] == 2589, "and goes when they arrive")
    Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2320)
    clock = clock + 10
    mine.__scripts.OnUpdate(mine, 1)
    Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2320)
    Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 4306)
    clock = clock + 10
    mine.__scripts.OnUpdate(mine, 1)
    C_AuctionHouse.GetItemKeyInfo = realInfo
end
ns.RefreshMine()
check(MineText():find("1 not checked yet", 1, true) and not MineText():find("None of your auctions is undercut", 1, true),
    "an auction that wasn't checked isn't called safe: " .. MineText())
-- Check pressed before the game has sent your auctions: they're looked up when they arrive.
local realCount = C_AuctionHouse.GetNumOwnedAuctions
C_AuctionHouse.GetNumOwnedAuctions = function() return 0 end
ns.CheckAuctions()
local before = #SEARCHED
C_AuctionHouse.GetNumOwnedAuctions = realCount
Fire("OWNED_AUCTIONS_UPDATED")
check(#SEARCHED == before + 1, "a Check pressed before your auctions arrived looks them up once they do")
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", SEARCHED[#SEARCHED])
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", SEARCHED[#SEARCHED])
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", SEARCHED[#SEARCHED])
Fire("AUCTION_HOUSE_CLOSED")
check(not mine:IsShown(), "closing the auction house closes it")

-- 0.5.0: one docked window with two tabs.
do
    ns.db.amShown, ns.db.amTab, ns.db.dockPoint = nil, nil, nil
    AuctionHouseFrame:Show()
    Fire("AUCTION_HOUSE_SHOW")
    local shop, mine = ns.ShoppingPanel(), ns.MinePanel()
    check(shop:IsShown() and not (mine and mine:IsShown()), "the auction house opens the window on Shopping lists only")
    shop.header.mineTab.__scripts.OnClick(shop.header.mineTab)
    mine = ns.MinePanel()
    check(mine:IsShown() and not shop:IsShown() and ns.db.amTab == "mine", "the Your auctions tab swaps to it in the same place")
    Fire("AUCTION_HOUSE_CLOSED")
    Fire("AUCTION_HOUSE_SHOW")
    check(mine:IsShown() and not shop:IsShown(), "and it opens on the tab used last")
    mine.header.close.__scripts.OnClick(mine.header.close)
    check(not mine:IsShown() and ns.db.amShown == false, "the x closes it")
    Fire("AUCTION_HOUSE_CLOSED")
    Fire("AUCTION_HOUSE_SHOW")
    check(not mine:IsShown() and not shop:IsShown(), "and it stays closed at the auction house until opened again")
    SlashCmdList.AUCTIONMATE("lists")
    check(shop:IsShown() and ns.db.amShown, "/auctionmate lists opens it again")
    Fire("AUCTION_HOUSE_CLOSED")
end

-- 0.5.1: the read's progress in the window's header.
do
    JUNKMATE_LOADED = true
    JunkMateScan = { reading = true, done = 400, total = 1000 }
    check(ns.ScanStatus() == "Reading prices 40%", "with JunkMate, its read shows as it goes: " .. tostring(ns.ScanStatus()))
    local saved = JunkMateDB
    JunkMateDB = nil
    JunkMateScan = { reading = false, finished = clock - 120, items = 900 }
    check(ns.ScanStatus() == "Prices up to date", "and once done, that prices are up to date: " .. tostring(ns.ScanStatus()))
    SlashCmdList.AUCTIONMATE("lists")
    ns.RefreshScanStatus()
    check(ns.ShoppingPanel().header.status:GetText() == "Prices up to date", "in the header of the open tab")
    local tip = {}
    for _, line in ipairs(ns.ScanTooltipLines()) do tip[#tip + 1] = line[1] end
    tip = table.concat(tip, " | ")
    check(tip:find("Last full read: 2 min ago, 900 items.", 1, true) and tip:find("Next read: by itself in 13 min", 1, true)
        and tip:find("JunkMate does the reading", 1, true), "hovering it tells the whole story: " .. tip)
    JunkMateScan = { reading = false, finished = clock - 7200, items = 900 }
    check(ns.ScanStatus() == "Prices from 2 h ago", "an old read says how old: " .. tostring(ns.ScanStatus()))
    JunkMateDB = saved
    JUNKMATE_LOADED = false
    ns.scan.reading, ns.scan.done, ns.scan.total = true, 50, 200
    check(ns.ScanStatus() == "Reading prices 25%", "without JunkMate, AuctionMate's own read shows")
    ns.scan.reading = false
end

-- 0.6.0: the empty lists say what to do; boxes say what goes in them.
do
    local lists, index = ns.db.lists, ns.db.listIndex
    ns.db.lists = {}
    ns.ShowAuctionTab("lists")
    local shop = ns.ShoppingPanel()
    check(AuctionMateShopping ~= nil and shop:IsShown(), "the lists tab is open")
    for _, f in pairs({ "AuctionMateShoppingAdd", "AuctionMateShoppingNew" }) do
        check(_G[f].hint and _G[f].hint:IsShown(), f .. " says what goes in it")
    end
    ns.db.lists, ns.db.listIndex = lists, index
    ns.RefreshShopping()
end


-- 0.7.1: an empty realm name is filled in from AltGlance the way it does:
-- the name most of this server's characters have.
do
    local realName, realGUID, realMemory = GetRealmName, UnitGUID, ns.db.realmNames
    GetRealmName = function() return "" end
    UnitGUID = function() return "Player-6928-0001" end
    ns.db.realmNames = {}
    AltGlanceDB = { chars = {
        ["Player-6928-0002"] = { realm = "Oakhill" },
        ["Player-6928-0003"] = { realm = "CAMWOW Realm 10" },
        ["Player-6928-0004"] = { realm = "CAMWOW Realm 10" },
    } }
    check(ns.RealmKey():find("^CAMWOW Realm 10%-"), "an empty realm name takes the one most of the server's characters have: " .. ns.RealmKey())
    AltGlanceDB = nil
    GetRealmName, UnitGUID, ns.db.realmNames = realName, realGUID, realMemory
end


-- 1.0.0: AuctionMate's own window in place of the game's.
do
    ns.db.house, ns.db.enabled = true, true
    ns.db.undercut, ns.db.warn = "copper", true
    local H = ns.H
    do
        local closed, realAfter, realClose, realBag = 0, C_Timer.After, CloseBackpack, CloseBag
        IsAnyBagOpen = function() return true end
        CloseBackpack = function() closed = closed + 1 end
        CloseBag = function() closed = closed + 1 end
        NUM_TOTAL_BAG_FRAMES = 5
        C_Timer.After = function(_, f) f() end
        ns.AuctionHouseWas = AuctionHouseFrame:IsShown()
        AuctionHouseFrame:Show()
        ns.db.hideBags = false
        H.Open()
        H.HideBags()
        check(closed == 0, "the bags stay open with the setting off")
        ns.db.hideBags = true
        H.Open()
        H.HideBags()
        check(closed == 6, "the bags close with AuctionMate's window: " .. closed)
        IN_COMBAT = true
        H.HideBags()
        check(closed == 6 or not InCombatLockdown, "but not in combat")
        IN_COMBAT = false
        Fire("AUCTION_HOUSE_CLOSED")
        H.HideBags()
        check(closed == 6, "nor with the window closed")
        if not ns.AuctionHouseWas then AuctionHouseFrame:Hide() end
        ns.AuctionHouseWas = nil
        C_Timer.After, CloseBackpack, CloseBag = realAfter, realClose, realBag
    end
    local function Click(button) assert(button.allowed ~= false, "pressed a grayed-out button"); button.__scripts.OnClick(button) end
    local function Button(words)
        local found
        for _, f in ipairs(Frames()) do
            local label = rawget(f, "label")
            -- The last one: the Buy button, not the Buy tab.
            if label and label.__text == words and f.__shown then found = f end
        end
        return found or error("no button says " .. words, 2)
    end
    local function ByLabel(start)
        for _, f in ipairs(Frames()) do
            local label = rawget(f, "label")
            if label and label.__text and label.__text:sub(1, #start) == start and f.__shown then return f end
        end
        error("no button starting " .. start, 2)
    end
    local function Row(words)
        local found
        for _, f in ipairs(Frames()) do
            if rawget(f, "item") and rawget(f, "name") and f.name.__text == words and f.__shown then found = f end
        end
        return found or error("no row says " .. words, 2)
    end
    local function Said(words)
        for _, f in ipairs(Frames()) do
            if rawget(f, "__text") and f.__text:find(words, 1, true) and f.__shown then return true end
        end
        return false
    end
    local calls = {}
    local function Note(name, result) C_AuctionHouse[name] = function(...) calls[#calls + 1] = { name, ... }; return result end end
    local function Last(name)
        for i = #calls, 1, -1 do if calls[i][1] == name then return calls[i] end end
    end
    for _, name in ipairs({ "SendBrowseQuery", "SendSearchQuery", "SendSellSearchQuery", "StartCommoditiesPurchase", "ConfirmCommoditiesPurchase",
        "CancelCommoditiesPurchase", "PlaceBid", "ConfirmPostCommodity", "ConfirmPostItem", "CancelAuction", "CloseAuctionHouse", "QueryOwnedAuctions" }) do Note(name) end
    Note("PostCommodity", false)
    Note("PostItem", false)
    GetMoney = function() return 1000000 end
    local LINEN = { itemID = 2589, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
    local SWORD = { itemID = 7001, itemLevel = 20, itemSuffix = 5, battlePetSpeciesID = 0 }
    C_AuctionHouse.GetBrowseResults = function() return {
        { itemKey = LINEN, totalQuantity = 60, minPrice = 100 }, { itemKey = SWORD, totalQuantity = 1, minPrice = 5000 } } end
    C_AuctionHouse.HasFullBrowseResults = function() return true end
    C_AuctionHouse.GetItemKeyInfo = function(key)
        if key.itemID == 2589 then return { itemName = "Linen Cloth", quality = 1, iconFileID = 1, isCommodity = true } end
        return { itemName = "Sword of the Bear", quality = 2, iconFileID = 2, isCommodity = false, isEquipment = true }
    end
    C_AuctionHouse.SupportsCopperValues = function() return true end
    LISTINGS[2589] = { { unitPrice = 100, quantity = 10, numOwnerItems = 0, totalNumberOfOwners = 1 },
        { unitPrice = 120, quantity = 50, numOwnerItems = 20, containsOwnerItem = true, totalNumberOfOwners = 2 } }
    C_AuctionHouse.GetNumItemSearchResults = function(key) return key.itemID == 7001 and 2 or 0 end
    C_AuctionHouse.GetItemSearchResultInfo = function(_, i) return ({
        { auctionID = 41, quantity = 1, buyoutAmount = 5000, minBid = 3000 }, { auctionID = 42, quantity = 1, buyoutAmount = 6000, containsOwnerItem = true } })[i] end

    ns.CloseAuctionWindow(false)
    Fire("AUCTION_HOUSE_SHOW")
    RunAfters()
    check(AuctionMateHouse and AuctionMateHouse:IsShown(), "the auction house opens AuctionMate's window")
    check(H.Current() == "buy", "on Buy")
    check(not (AuctionMateShopping and AuctionMateShopping:IsShown()), "and the side panels stay away")

    ns.db.lists = { { name = "Bags", items = { { id = 2589, name = "Linen Cloth", want = 900 } } } }
    do
        -- The scroll bar: 140 tall in the stub, so 40 rows overflow it.
        do  -- The Sell tab's names: two lines when long; other lists cut them off.
            local function Lines(wrap)
                local list = H.List(AuctionMateHouse, { fill = function() end, wrapName = wrap, columns = {} })
                local wrapped, most
                local realText = H.Text
                H.Text = function(...)
                    local text = realText(...)
                    rawset(text, "SetWordWrap", function(_, on) wrapped = on end)
                    rawset(text, "SetMaxLines", function(_, n) most = n end)
                    return text
                end
                list:SetItems({ { name = "Handstitched Leather Bracers" } })
                H.Text = realText
                return wrapped, most
            end
            local wrapped, most = Lines(true)
            check(wrapped == true and most == 2, "a long name takes a second line, no more")
            wrapped, most = Lines(nil)
            check(wrapped == false and most == nil, "other lists keep names on one line")
        end
        local list = H.List(AuctionMateHouse, { fill = function() end, nameTitle = "x", columns = {} })
        local items = {}
        for i = 1, 40 do items[i] = {} end
        list:SetItems(items)
        local y, cursor = 0, GetCursorPosition
        GetCursorPosition = function() return 0, y end
        list.bar.GetTop = function() return 1000 end
        y = 1000 - 10
        list.bar.__scripts.OnMouseDown(list.bar, "LeftButton")
        y = 1000 - 10 - 48
        list.bar.__scripts.OnUpdate(list.bar)
        local most = 40 * H.M.row - 140
        check(math.abs(list.at - most / 2) < 1, "dragging the scroll bar halfway scrolls halfway: " .. list.at .. " of " .. most)
        y = -5000
        list.bar.__scripts.OnUpdate(list.bar)
        check(list.at == most, "and no further than the end")
        list.bar.__scripts.OnMouseUp(list.bar)
        check(not list.bar.__scripts.OnUpdate, "letting go lets go")
        GetCursorPosition = cursor
    end
    H.Home()
    check(H.HomeList()[1].head == "Still to buy: Bags" and H.HomeList()[2].need > 0, "it starts with what's still to buy")
    Click(Row("Linen Cloth"))
    check(Last("SendBrowseQuery")[2].searchString == "Linen Cloth", "pressing one searches for it")
    check(H.Back() and AuctionMateHouse:IsShown() and Said("Still to buy: Bags"), "back goes to the starting list")
    check(H.FiltersSet() == 0, "no filters to begin with")
    Click(Button("Filters"))
    Click(ByLabel("|cff909090Off|r   Only what I can use"))
    Click(ByLabel("|cff50d050On|r   Poor"))
    Click(Button("Around my level"))
    check(ByLabel("Filters (3)"), "the button says how many filters are on")
    Click(Button("Search with these"))
    local sent = Last("SendBrowseQuery")[2]
    local has = {}
    for _, f in ipairs(sent.filters) do has[f] = true end
    check(has[2] and not has[6] and has[7] and sent.minLevel == 17 and sent.maxLevel == 22, "and the search uses them")
    Click(Button("Clear filters"))
    check(H.FiltersSet() == 0, "Clear puts them back")
    ns.db.history[ns.RealmKey()][515151] = { { math.floor(time() / 86400) - 1, 100 }, { math.floor(time() / 86400), 100 } }
    ns.db.history[ns.RealmKey()][616161] = { { math.floor(time() / 86400) - 1, 40 }, { math.floor(time() / 86400), 249 } }
    check(ns.UsualPrice(616161) == 249 and ns.AgainstUsual(616161, 250) == nil, "two days that disagree aren't a usual price")
    check(ns.AgainstUsual(515151, 50) == "50% under", "several days of prices: says how it compares")
    check(ns.AgainstUsual(515151, 50, { itemID = 515151, itemSuffix = 9 }) == nil, "but not for an ending that shares its price with others")
    check(ns.AgainstUsual(424242, 5) == nil, "no usual price, nothing said about it")
    C_AuctionHouse.IsThrottledMessageSystemReady = function() return false end
    local earlier = Last("SendBrowseQuery")
    H.Search("wool")
    H.Search("linen")
    check(Last("SendBrowseQuery") == earlier, "a search waits until the auction house is ready")
    Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    check(not Said("kinds of thing found"), "an older search's answer isn't shown meanwhile")
    C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end
    Fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    check(Last("SendBrowseQuery")[2].searchString == "linen", "then the latest goes out")
    check(H.Search("linen"), "a search goes out")
    check(Last("SendBrowseQuery")[2].searchString == "linen", "for the words typed")
    Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    -- A further page: only its own results are read and added.
    do
        local real, reads = C_AuctionHouse.GetBrowseResults, 0
        C_AuctionHouse.GetBrowseResults = function() reads = reads + 1; return real() end
        Fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", { { itemKey = { itemID = 7002, itemLevel = 20, itemSuffix = 0, battlePetSpeciesID = 0 }, totalQuantity = 1, minPrice = 777 } })
        check(reads == 0, "a new page of results doesn't read the whole search again")
        check(ns.UsualPrice(7002) == 777, "its prices are noted")
        check(Said("3 kinds of thing found"), "and it's added to the list")
        C_AuctionHouse.GetBrowseResults = real
        Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
    end
    Click(Row("Linen Cloth"))
    Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
    check(Said("1 for 1s"), "stackable goods: one costs the cheapest")
    Click(Button("+10"))
    check(Said("10 for 10s"), "and +10 from one makes ten")
    Click(Button("+10"))
    check(Said("20 for 22s"), "past the cheapest listing the next one's price counts")
    local total, got = ns.CostOf({ { price = 120, quantity = 50, mine = 20 } }, 40)
    check(got == 30 and total == 3600, "your own aren't counted")
    Click(Button("Buy"))
    check(Last("StartCommoditiesPurchase")[3] == 20, "Buy asks the game for a price")
    check(not Last("ConfirmCommoditiesPurchase"), "and pays nothing yet")
    Fire("COMMODITY_PRICE_UPDATED", 110, 2200)
    Click(ByLabel("Confirm: pay 22s"))
    check(Last("ConfirmCommoditiesPurchase")[3] == 20, "Confirm pays")
    Fire("COMMODITY_PURCHASE_SUCCEEDED")
    check(Said("Bought 20 Linen Cloth"), "and it says what was bought")
    Click(Button("Buy"))
    Click(Button("+1"))
    check(Last("CancelCommoditiesPurchase"), "changing the number drops the held price")
    check(H.Back() and AuctionMateHouse:IsShown(), "back leaves the item, not the auction house")

    -- Resting on a row looks its auctions up quietly, so the tooltip can
    -- show the full item ("of the Bear" stats and all).
    do
        ns.db.linkByName = nil
        local realInfo = C_AuctionHouse.GetItemSearchResultInfo
        C_AuctionHouse.GetItemSearchResultInfo = function(key, i)
            local info = realInfo(key, i)
            if info then info.itemLink = "|Hitem:7001::::::::20:1486:::1:12725::::::|h[Sword of the Bear]|h" end
            return info
        end
        local tips, realTip = 0, H.Tip
        H.Tip = function(...) tips = tips + 1; return realTip(...) end
        GameTooltip.IsOwned = function() return true end
        local sword = Row("Sword of the Bear")
        local before = #calls
        sword.__scripts.OnEnter(sword)
        check(#calls == before, "nothing is asked the moment the pointer arrives")
        RunAfters()
        check(Last("SendSearchQuery") and Last("SendSearchQuery")[2].itemID == 7001, "resting on a row looks its auctions up")
        local shownTips = tips
        Fire("ITEM_SEARCH_RESULTS_UPDATED", SWORD)
        check(H.KnownLink("Sword of the Bear", 7001) and tips == shownTips + 1, "the full item is remembered and the tooltip redrawn")
        check(AuctionMateHouse:IsShown() and Row("Sword of the Bear"), "and the list stays as it was")
        local after = #calls
        sword.__scripts.OnEnter(sword); RunAfters()
        check(#calls == after, "once known, it isn't looked up again")
        H.Tip, GameTooltip.IsOwned, C_AuctionHouse.GetItemSearchResultInfo = realTip, nil, realInfo
        ns.db.linkByName = nil
    end
    -- Sort: level, highest first; no level last.
    do
        local list = { { itemID = 1, price = 5, name = "a", have = 1 }, { itemID = 2, price = 9, name = "b", have = 1 },
            { itemID = 3, price = 1, name = "c", have = 1 }, { itemID = 4, price = 2, name = "d", have = 1 } }
        local realNeeds = H.NeedsLevel
        H.NeedsLevel = function(id) return ({ [1] = 10, [2] = 20, [3] = nil, [4] = 20 })[id] end
        local was = H.SortBy()
        H.SortBy("level"); H.SortHere(list); H.SortBy(was)
        H.NeedsLevel = realNeeds
        check(list[1].itemID == 4 and list[2].itemID == 2 and list[3].itemID == 1 and list[4].itemID == 3,
            "Sort: level puts the highest first, cheapest first within a level")
        check(ByLabel("Sort: cheapest"), "the sort button starts on cheapest")
    end

    Click(Row("Sword of the Bear"))
    Fire("ITEM_SEARCH_RESULTS_UPDATED", SWORD)
    Click(Row(ns.MoneyText(5000)))
    Click(Button("Buy"))
    check(not Last("PlaceBid"), "one press on Buy doesn't buy gear")
    Click(ByLabel("Sure? Pay"))
    check(Last("PlaceBid")[2] == 41 and Last("PlaceBid")[3] == 5000, "the second does")
    check(Said("Buying..."), "Buy waits for the answer")
    Click(Row(ns.MoneyText(6000)))
    check(ByLabel("Yours").allowed == false, "your own can't be bought")
    H.Back()

    -- Selling.
    local bag = { { itemID = 2589, stackCount = 20, iconFileID = 1, quality = 1, hyperlink = "|Hitem:2589|h[Linen Cloth]|h" },
        { itemID = 2589, stackCount = 5, iconFileID = 1, quality = 1, hyperlink = "|Hitem:2589|h[Linen Cloth]|h" },
        { itemID = 99, stackCount = 1, isBound = true } }
    C_Container = { GetContainerNumSlots = function(i) return i == 0 and 4 or 0 end,
        GetContainerItemInfo = function(b, s) return b == 0 and bag[s] or nil end }
    ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s, GetBagAndSlot = function(self) return self.bag, self.slot end } end }
    C_Item.DoesItemExist = function(location) return bag[location.slot] ~= nil end
    Enum.ItemCommodityStatus = { Unknown = 0, Item = 1, Commodity = 2 }
    C_AuctionHouse.IsSellItemValid = function() return true end
    C_AuctionHouse.GetItemCommodityStatus = function() return 2 end
    C_AuctionHouse.GetAvailablePostCount = function() return 25 end
    C_AuctionHouse.GetItemKeyFromItem = function() return LINEN end
    C_AuctionHouse.CalculateCommodityDeposit = function() return 50 end
    LISTINGS[2589][2].containsOwnerItem = nil
    H.SellLocation(ItemLocation:CreateFromBagAndSlot(0, 2))
    check(H.Current() == "sell", "right-clicking something in the bags opens Sell")
    local list = ns.Sellable()
    check(#list == 1 and list[1].count == 25, "stacks of one thing are one line, bound things are left out")
    do
        -- None for sale: the game only says it has new results.
        local had = LISTINGS[2589]
        LISTINGS[2589] = {}
        AFTERS = {}
        C_AuctionHouse.HasSearchResults = function() return false end
        Fire("AUCTION_HOUSE_NEW_RESULTS_RECEIVED", LINEN)
        RunAfters()
        check(not Said("Nobody else is selling this right now."), "it never guesses that nobody else is selling")
        C_AuctionHouse.HasSearchResults = function() return true end
        Fire("AUCTION_HOUSE_NEW_RESULTS_RECEIVED", LINEN)
        RunAfters()
        check(Said("Nobody else is selling this right now."), "with none for sale it says so")
        LISTINGS[2589] = had
    end
    Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
    check(ByLabel("Post 25 at 99c each"), "the price starts just under the lowest, for all of them")
    Click(ByLabel("Post 25 at 99c each"))
    if not Last("PostCommodity") then Click(ByLabel("Sure?")) end
    local post = Last("PostCommodity")
    check(post and post[4] == 25 and post[5] == 99, "Post puts them up at that price")
    local posts = #calls
    H.PressPost()
    check(#calls == posts, "pressing again before the game answers posts nothing more")
    local before = {}
    for i, day in ipairs((ns.db.history[ns.RealmKey()] or {})[2589] or {}) do before[i] = day[1] .. ":" .. day[2] end
    Fire("AUCTION_HOUSE_AUCTION_CREATED", 7)
    check(Said("Up for sale: Linen Cloth x25"), "and it says so when it's up")
    local after = {}
    for i, day in ipairs((ns.db.history[ns.RealmKey()] or {})[2589] or {}) do after[i] = day[1] .. ":" .. day[2] end
    check(table.concat(before, ",") == table.concat(after, ","),
        "your own post isn't noted as a market price (1.9.0): " .. table.concat(before, ",") .. " -> " .. table.concat(after, ","))
    ns.db.warn = true
    check(ns.PriceWorry(2589, 1) ~= nil, "a price under the vendor's is worrying")
    Note("PostCommodity", true)
    H.PressPost()
    if #calls == posts then H.PressPost() end
    check(not Last("ConfirmPostCommodity"), "when the game asks to be sure, nothing is confirmed by itself")
    Fire("AUCTION_HOUSE_POST_WARNING")
    Click(ByLabel("The game asks"))
    check(Last("ConfirmPostCommodity"), "the next press confirms")

    -- A post while every price is being fetched, or one the game loses.
    do
        local savedState, savedCount, savedReady, savedTime = ns.PriceState, C_Item.GetItemCount, C_AuctionHouse.IsThrottledMessageSystemReady, GetTime
        local fetching, had, now, ready = true, 25, GetTime(), true
        ns.PriceState = function() local s = savedState(); s.fetching = fetching; return s end
        C_Item.GetItemCount = function() return had end
        C_AuctionHouse.IsThrottledMessageSystemReady = function() return ready end
        GetTime = function() return now end
        local sell = H.View("sell")
        local function Sent() local n = 0; for _, c in ipairs(calls) do if c[1] == "PostCommodity" then n = n + 1 end end return n end
        Note("PostCommodity", false)
        ns.db.warn = false
        Fire("AUCTION_HOUSE_AUCTION_CREATED", 8)
        H.SellLocation(ItemLocation:CreateFromBagAndSlot(0, 2)); Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
        local was = Sent()
        H.RefreshSell()
        local button = ByLabel("Reading prices, one moment")
        check(button and not button.allowed, "while every price is fetched, Post waits and says why")
        H.PressPost()
        check(Sent() == was, "and nothing is sent")
        fetching = false; sell.tick()
        check(ByLabel("Post 25").allowed, "then it comes back by itself")
        ready = false; H.PressPost()
        check(Sent() == was and Said("The auction house is busy"), "nothing is sent while the game can't take it, as in its own window")
        ready = true; H.PressPost()
        check(Sent() == was + 1, "a moment later it goes out")
        Fire("AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED")
        now = now + 1; sell.tick()
        check(not Said("Not posted"), "a lost message isn't called a failed post right away")
        now = now + 2; sell.tick()
        check(Said("Not posted: the auction house didn't answer. Press Post again."), "still all in the bags: not posted")
        H.PressPost(); had = 0; now = now + 9; sell.tick()
        check(Said("Look in My auctions before you post it again."), "gone from the bags: look before posting again")
        -- The mouse pointer resting on a row, unseen, while the cursor is on another.
        do
            local pads, where = H.PadUI, ns.PadHints.Current
            local told, list = {}, nil
            list = H.List(CreateFrame("Frame"), { fill = function() end, tip = function(item) told[#told + 1] = item.name end })
            list:SetItems({ { name = "Scale" }, { name = "Cloak" } })
            local scale, cloak = list.rows[1], list.rows[2]
            local pad, at, mine = true, scale, true
            H.PadUI = function() return pad end
            ns.PadHints.Current = function() return at, mine end
            scale.__scripts.OnEnter(scale)
            check(told[#told] == "Scale" and list.tipRow == scale, "pointer: the cursor's row is told about")
            cloak.__scripts.OnEnter(cloak)
            check(#told == 1 and list.tipRow == scale, "pointer: one the pointer rests on isn't")
            cloak.__scripts.OnLeave(cloak)
            check(list.tipRow == scale, "pointer: and its leaving takes nothing away")
            scale.__scripts.OnLeave(scale)
            check(list.tipRow == nil, "pointer: the cursor leaving does")
            at = cloak; cloak.__scripts.OnEnter(cloak)
            check(told[#told] == "Cloak", "pointer: the cursor's next row is told about")
            pad = false; at = nil; mine = false; scale.__scripts.OnEnter(scale)
            check(told[#told] == "Scale", "pointer: with a mouse, as before")
            H.PadUI, ns.PadHints.Current = pads, where
        end
        -- A long message takes two smaller lines; a short one is back to one.
        local line
        H.Say("ZZ short")
        for _, f in ipairs(Frames()) do if rawget(f, "__text") == "ZZ short" then line = f end end
        local wide = 500
        line.GetUnboundedStringWidth = function() return wide end
        line.GetWidth = function() return 300 end
        H.Say("ZZ a message longer than its room")
        check(line.small == true, "a long message goes on two smaller lines")
        H.Say("ZZ a message longer than its room", false, "ZZ line one\nat its price")
        check(line.__text == "ZZ line one\nat its price", "with its own two lines when it has them: a price isn't broken in two")
        H.FitFooter()
        check(line.small == true, "and it stays that way while the hints change")
        wide = 200; H.FitFooter()
        check(line.small == true and line.__text == "ZZ line one\nat its price", "also when they leave more room: no jumping back")
        do
            local pads = H.PadUI
            H.PadUI = function() return true end
            H.Say("ZZ short", false, "ZZ\nshort")
            check(line.__text == "ZZ\nshort", "with a controller it starts on its two lines")
            H.Say("ZZ short")
            check(line.small == false and line.__text == "ZZ short", "one without two lines of its own is on one")
            H.PadUI = pads
        end
        wide = 200; H.Say("ZZ short", false, "ZZ\nshort")
        check(line.__text == "ZZ short", "one with room is on one line")
        H.Say("ZZ short")
        check(line.small == false, "a short one on one again")
        ns.PriceState, C_Item.GetItemCount, C_AuctionHouse.IsThrottledMessageSystemReady, GetTime = savedState, savedCount, savedReady, savedTime
        ns.db.warn = true
    end

    -- My auctions, and the lists.
    C_AuctionHouse.GetNumOwnedAuctions = function() return 1 end
    C_AuctionHouse.GetOwnedAuctionInfo = function() return { auctionID = 77, itemKey = LINEN, itemLink = "[Linen Cloth]", quantity = 5, buyoutAmount = 200 } end
    H.StepTab(1)
    check(H.Current() == "mine", "RB goes to the next tab")
    Click(Row("Linen Cloth"))
    Click(Button("Cancel this auction"))
    check(not Last("CancelAuction"), "one press doesn't cancel")
    Click(ByLabel("Sure?"))
    check(Last("CancelAuction")[2] == 77, "two do")
    H.StepTab(1)
    check(H.Current() == "lists", "then the lists")
    ns.AddToList(nil, 2589, "Linen Cloth", 30)
    H.RefreshLists()
    local row
    for _, f in ipairs(Frames()) do if rawget(f, "item") and f.item.want and f.item.name == "Linen Cloth" then row = f end end
    Click(row)
    Click(Button("Find it"))
    check(H.Current() == "buy" and Last("SendBrowseQuery")[2].searchString == "Linen Cloth", "Find it searches on Buy")

    H.UseGame(true)
    check(not AuctionMateHouse:IsShown() and Button("AuctionMate's window"), "the game's window is one press away")
    H.UseGame(false)
    check(AuctionMateHouse:IsShown(), "and so is the way back")
    check(H.GoTarget() and H.GoTarget().glyph, "a green button carries the controller's Y")
    check(H.glyphFrom ~= nil, "and the Y is drawn one way or the other: " .. tostring(H.glyphFrom))
    -- Y while the game's controller menus hold it: bound back to the green button.
    do
        local bound = {}
        SetOverrideBindingClick = function(owner, _, key, name) bound[owner] = bound[owner] or {}; bound[owner][key] = name end
        ClearOverrideBindings = function(owner) bound[owner] = nil end
        GetBindingAction = function() return "CLICK SomeoneElse:LeftButton" end
        for _, f in ipairs(Frames()) do
            local s = f.__scripts
            if s.OnUpdate and s.OnEvent and s.OnHide and f ~= AuctionMateHouse then s.OnUpdate(f, 1) end
        end
        local y
        for _, keys in pairs(bound) do y = y or keys.PAD4 end
        check(y == "AuctionMateHouseGo" and _G.AuctionMateHouseGo, "when the game takes Y, it is bound back to the green button")
        check(rawget(AuctionMateHouse, "FocusGamepad") and rawget(AuctionMateHouse, "UnfocusGamepad") == nil, "and nothing of the game's own controller tables is touched")
        SetOverrideBindingClick, ClearOverrideBindings, GetBindingAction = nil, nil, nil
    end
    Fire("AUCTION_HOUSE_CLOSED")
    check(not AuctionMateHouse:IsShown(), "leaving the auctioneer closes it")
    check(ns.db.debugLog == nil and ns.db.debugState == nil, "no test notes are kept")
    local noted = ns.ErrorText()
    check(noted:find(": 0 errors", 1, true), "nothing went wrong on the way: " .. noted)
end

-- Closed in a fight, the game still holds the window (it allows no changes to
-- the controller then): let go once the fight is over, and the game's yellow
-- pointer left up with nothing open is put away.
do
    local H = ns.H
    local window = H.Frame()
    if window then window:Hide() end
    local let, put = nil, false
    GamepadMode = { FrameControlsManager = { shownFrames = { window }, GetShownFrameCount = function() return 0 end,
        FrameHidden = function(_, f) let = f end } }
    SmartNavigation = { IsShown = function() return true end, GetAlpha = function() return 1 end, HideCursor = function() put = true end }
    Fire("PLAYER_REGEN_ENABLED")
    check(window == nil or let == window, "closed in a fight: the game is told once the fight is over")
    check(put, "the game's pointer left up with nothing open is put away")
    GamepadMode.FrameControlsManager.GetShownFrameCount = function() return 1 end
    put = false
    check(not H.PointerLeftOver() and not put, "while a game window is open the pointer is left alone")
    GamepadMode, SmartNavigation = nil, nil
end

-- Old prices are forgotten: days past two weeks (even for an item never
-- searched again), items left with nothing, and records kept under a
-- realm name the game hadn't given yet.
do
    local today = math.floor(time() / 86400)
    ns.db.history["-Alliance"] = { [1] = { { today, 5 } } }
    ns.db.history[ns.RealmKey()][818181] = { { today - 30, 10 }, { today - 20, 12 } }
    ns.db.history[ns.RealmKey()][828282] = { { today - 30, 10 }, { today - 1, 11 } }
    ns.db.latest = ns.db.latest or {}
    ns.db.latest["-Alliance"] = { [1] = 5 }
    ns.PruneHistory()
    local mine = ns.db.history[ns.RealmKey()]
    check(ns.db.history["-Alliance"] == nil and ns.db.latest["-Alliance"] == nil, "records under an empty realm name are dropped")
    check(mine[818181] == nil, "an item whose prices are all old is forgotten")
    check(#mine[828282] == 1 and mine[828282][1][2] == 11, "an item keeps its recent days")
end

-- Upgrades: the talent path (TalentMate's build, else talents, else the
-- usual leveling spec), gear judged by it, the Upgrades list, the plan.
do
    local saved = { UnitGUID, UnitLevel, UnitClass, UnitName, C_Item.GetItemInfo, C_Item.GetItemStats, GetInventoryItemLink,
        GetNumTalentTabs, GetTalentTabInfo, C_ClassTalents }
    UnitGUID = function() return "Player-11-0042" end
    UnitLevel = function() return 20 end
    UnitClass = function() return "Paladin", "PALADIN" end
    UnitName = function() return "Benno", "Oakhill" end
    C_ClassTalents = nil
    TalentMateCharDB = { build = "paladin-ret-leveling" }
    ns.ForgetSpec()
    local key, from = ns.MySpec()
    check(key == "PALADIN/retribution" and from == "your TalentMate build", "the path is TalentMate's build, short names too: " .. tostring(key))
    TalentMateCharDB = { build = "paladin-holy-wowhead" }
    ns.ForgetSpec()
    check(ns.MySpec() == "PALADIN/holy", "a Wowhead build names its spec")
    TalentMateCharDB = nil
    GetNumTalentTabs = function() return 3 end
    local TABS = { { "Holy", 0 }, { "Protection", 5 }, { "Retribution", 2 } }
    GetTalentTabInfo = function(i) return TABS[i][1], "icon", TABS[i][2] end
    ns.ForgetSpec()
    key, from = ns.MySpec()
    check(key == "PALADIN/protection" and from == "your talents", "without TalentMate: the tree with the most points")
    GetNumTalentTabs = nil
    ns.ForgetSpec()
    key, from = ns.MySpec()
    check(key == "PALADIN/retribution" and from:find("usual", 1, true), "no talents yet: the class's usual leveling spec")
    check(ns.SpecWords("HUNTER/beast-mastery") == "Beast Mastery", "spec names in words")

    -- The same item, judged by two paths.
    local STATS = {
        ["int:staff"] = { ITEM_MOD_INTELLECT_SHORT = 10, ITEM_MOD_SPIRIT_SHORT = 4 },
        ["str:mace"] = { ITEM_MOD_STRENGTH_SHORT = 5, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 8 },
        ["item:101"] = { ITEM_MOD_STRENGTH_SHORT = 9, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 12 },
        ["item:102"] = { ITEM_MOD_STRENGTH_SHORT = 6, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 9 },
        ["item:103"] = { ITEM_MOD_STRENGTH_SHORT = 20, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 20 },
        ["item:104"] = { ITEM_MOD_STAMINA_SHORT = 1 },
        ["item:105"] = { ITEM_MOD_STRENGTH_SHORT = 6, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 9 },
    }
    C_Item.GetItemStats = function(link) return STATS[link] end
    local holy = ns.GearCompare("int:staff", "INVTYPE_2HWEAPON", { [16] = "str:mace" }, "PALADIN", "PALADIN/holy")
    local ret = ns.GearCompare("int:staff", "INVTYPE_2HWEAPON", { [16] = "str:mace" }, "PALADIN", "PALADIN/retribution")
    -- 1.11.4: a Protection character's shield is never traded for a two-hander.
    local both = { [16] = "int:staff", [17] = "int:staff" }
    local prot = ns.GearCompare("str:mace", "INVTYPE_2HWEAPON", both, "WARRIOR", "WARRIOR/protection")
    check(prot.verdict == "worse" and prot.gain < 0 and prot.stats[1].text == "no shield", "Protection: a two-hander costs the shield, so it's worse")
    local arms = ns.GearCompare("str:mace", "INVTYPE_2HWEAPON", both, "WARRIOR", "WARRIOR/arms")
    check(arms.verdict == "better", "Arms: the same two-hander is better: " .. arms.verdict)
    check(not ns.CostsShield("WARRIOR/protection", "INVTYPE_WEAPON") and not ns.CostsShield("WARRIOR/protection", "INVTYPE_SHIELD"), "one-handers and shields are fine for Protection")
    check(holy.verdict == "better" and holy.spec == "PALADIN/holy" and holy.gain > 0, "a caster staff is better for a Holy paladin")
    check(ret.verdict == "worse" and ret.gain < 0, "and worse for a Retribution one")

    -- Upgrades follow the SecondOpinion plan of the character you're on:
    -- its open gear goals, met by items for sale that suit your path.
    local INFO = {
        [101] = { "Ironforge Maul", 3, 25, 18, "INVTYPE_2HWEAPON", 2, 5 },
        [102] = { "Cheap Maul", 2, 21, 15, "INVTYPE_2HWEAPON", 2, 5 },       -- item level under the goal
        [103] = { "Big Maul", 3, 35, 30, "INVTYPE_2HWEAPON", 2, 5 },         -- level 30
        [104] = { "Tiny Ring", 2, 20, 10, "INVTYPE_FINGER", 4, 0 },
        [105] = { "Dear Maul", 2, 23, 15, "INVTYPE_2HWEAPON", 2, 5 },        -- does less, costs less: stays
        [106] = { "Clay Ring", 2, 20, 17, "INVTYPE_FINGER", 4, 0 },          -- no stats known
        [107] = { "Int Staff", 3, 30, 15, "INVTYPE_2HWEAPON", 2, 10 },       -- not for a Retribution paladin
        [108] = { "Shiny Tunic", 2, 20, 15, "INVTYPE_CHEST", 4, 3 },         -- the chest goal is met
        ["str:mace"] = { "Old Mace", 1, 19, 10, "INVTYPE_2HWEAPON", 2, 5 },
        ["chest:worn"] = { "Old Tunic", 1, 12, 10, "INVTYPE_CHEST", 4, 3 },
    }
    STATS["item:105"] = { ITEM_MOD_STRENGTH_SHORT = 6, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 9 }
    STATS["item:106"] = {}
    STATS["item:107"] = { ITEM_MOD_INTELLECT_SHORT = 20 }
    STATS["item:108"] = { ITEM_MOD_STRENGTH_SHORT = 9 }
    STATS["chest:worn"] = { ITEM_MOD_STRENGTH_SHORT = 1 }
    local SELL = {}   -- what a vendor pays
    C_Item.GetItemInfo = function(id)
        local i = INFO[id]
        if i then return i[1], type(id) == "number" and ("item:" .. id) or id, i[2], i[3], i[4], "", "", 1, i[5], "icon", SELL[id] or 0, i[6], i[7] end
    end
    GetInventoryItemLink = function(_, slot) if slot == 16 then return "str:mace" end if slot == 5 then return "chest:worn" end end
    ns.db.latest = ns.db.latest or {}
    ns.db.latest[ns.RealmKey()] = { [101] = 50000, [102] = 9000, [103] = 100, [104] = 50, [105] = 20000, [106] = 35, [107] = 10, [108] = 10 }
    TalentMateCharDB = { build = "paladin-ret-leveling" }
    local PLAN = { by = "Claude", written = "2026-12-06", goals = {
        { slot = "Main hand", itemLevel = 22 }, { slot = "Ring 1", itemLevel = 15 }, { slot = "Chest", itemLevel = 10 } } }
    SecondOpinion_ActivePlan = function() return PLAN end
    ns.ForgetSpec(); ns.ForgetUpgrades()
    local got
    local function Names(result)
        local out = {}
        for _, item in ipairs(result.list) do out[#out + 1] = item.name .. (item.soon and " soon" or "") end
        return table.concat(out, ",")
    end
    ns.FindUpgrades(function(result) got = result end)
    check(got and got.plan and got.plan.open == 2 and got.spec == "PALADIN/retribution", "the plan's open goals, judged for your path")
    local chest
    for _, goal in ipairs(got.goals) do if goal.slot == 5 then chest = goal end end
    check(chest and chest.met and chest.worn == 12, "a goal you already meet is done")
    check(Names(got) == "Ironforge Maul,Dear Maul,Tiny Ring", "only items that meet an open goal and suit the path; a cheaper one that does less stays: " .. Names(got))
    check(ns.UpgradeTag(101) == "plan" and select(2, ns.UpgradeTag(101)):find("Main hand item level 22+", 1, true), "the Buy list marks what meets the plan")
    check(ns.UpgradeTag(102) == nil and ns.UpgradeTag(106) == nil and ns.UpgradeTag(107) == nil and ns.UpgradeTag(108) == nil,
        "and nothing under the item level, without stats, wrong for the path, or for a goal already met")
    local ring = got.list[3]
    local ringText = ring and ns.CompareText(ring.result) or ""
    check(ringText:find("(empty slot)", 1, true) and ringText:find("+", 1, true), "an empty slot's item shows its stats, so choices compare: " .. ringText)
    -- Your AI's picks (from the pasted SecondOpinion plan): first, whatever the score says.
    PLAN.goals[1].picks = { 102 }
    -- Bought once: known by its full link too. Still shown once.
    ns.db.linkByName = ns.db.linkByName or {}
    ns.db.linkByName["Cheap Maul"] = "item:102:bought"
    INFO["item:102:bought"], STATS["item:102:bought"] = INFO[102], STATS["item:102"]
    ns.ForgetUpgrades(); ns.ForgetTags()
    ns.FindUpgrades(function(result) got = result end)
    local _, cheapCount = Names(got):gsub("Cheap Maul", "")
    check(cheapCount == 1, "an AI pick known by its number and by a full link shows once: " .. Names(got))
    ns.db.linkByName["Cheap Maul"] = nil
    -- Two asks while one look is under way: both are answered.
    local answered = 0
    local realAfter = C_Timer.After
    local queued = {}
    C_Timer.After = function(_, fn) queued[#queued + 1] = fn end
    local realClock = debugprofilestop
    local tick = 0
    debugprofilestop = function() tick = tick + 100; return tick end
    ns.ForgetUpgrades()
    ns.FindUpgrades(function() answered = answered + 1 end)
    ns.FindUpgrades(function() answered = answered + 1 end)
    debugprofilestop = realClock
    while #queued > 0 do table.remove(queued, 1)() end
    C_Timer.After = realAfter
    check(answered == 2, "a second ask waits for the look under way instead of stopping it (Look again stuck): " .. answered)
    ns.ForgetUpgrades(); ns.ForgetTags()
    ns.FindUpgrades(function(result) got = result end)
    check(got.list[1].name == "Cheap Maul" and got.list[1].pick == 1 and Names(got):find("Ironforge Maul", 1, true),
        "your AI's pick comes first, beside the best few: " .. Names(got))
    check(ns.UpgradeReason(got.list[1])[1]:find("Your AI's pick first", 1, true), "its tooltip says your AI picked it")
    local choices = AuctionMate_GearChoices()
    check(choices and choices.goals[1].word == "Main hand" and #choices.goals[1].items >= 2 and choices.goals[1].items[1].change ~= nil
        and not choices.goals[1].items[1].change:find("|c", 1, true), "SecondOpinion's report gets the choices for each open goal, in plain text")
    PLAN.goals[1].picks = nil
    ns.ForgetUpgrades(); ns.ForgetTags()
    PLAN.goals[1].why = "Auto-attack is most of your damage"
    ns.ForgetUpgrades()
    ns.FindUpgrades(function(result) got = result end)
    local reason = ns.UpgradeReason(got.list[1])
    check(reason[1] == "Why this: your plan wants Main hand item level 22+ (you wear 19); this is 25."
        and reason[2]:find("^Good for Retribution: %+") and reason[3] == "Plan: Auto-attack is most of your damage",
        "the tooltip says why, in a few short lines: " .. table.concat(reason, " / "))
    ns.ForgetTags()
    local _, words = ns.UpgradeTag(101)
    check(words:find("Why this:", 1, true) and words:find("\nPlan: ", 1, true), "the Buy list's tooltip says the same")
    local again
    ns.FindUpgrades(function(result) again = result end)
    check(again == got, "kept until prices, gear, level, path or plan change")
    UnitLevel = function() return 28 end
    ns.ForgetUpgrades()
    ns.FindUpgrades(function(result) got = result end)
    check(not Names(got):find("Big Maul", 1, true), "a few levels off: not shown, only what you can wear now: " .. Names(got))
    -- Just after login what you wear isn't loaded: wait, don't call goals open.
    do
        local mace, tunic = INFO["str:mace"], INFO["chest:worn"]
        local real = C_Item.GetDetailedItemLevelInfo
        C_Item.GetDetailedItemLevelInfo = function() return 0 end
        INFO["chest:worn"] = nil
        ns.ForgetUpgrades()
        ns.FindUpgrades(function(result) got = result end)
        local worn
        for _, goal in ipairs(got.goals) do if goal.slot == 5 then worn = goal end end
        check(got.plan.open == 2 and worn.loading and not worn.worn and got.waiting >= 1, "a goal whose worn item is still loading isn't open, and it looks again")
        INFO["str:mace"] = nil
        local goals = PLAN.goals
        PLAN.goals = { goals[1], goals[3] }
        ns.ForgetUpgrades()
        ns.FindUpgrades(function(result) got = result end)
        check(got.noPlan == "loading" and got.waiting == 2 and #got.list == 0, "nothing loaded yet: it says so, not that all is met")
        PLAN.goals = goals
        INFO["str:mace"], INFO["chest:worn"], C_Item.GetDetailedItemLevelInfo = mace, tunic, real
        ns.ForgetUpgrades()
    end
    -- SecondOpinion owns the plan.
    SecondOpinion_ActivePlan = nil
    ns.ForgetUpgrades(); ns.ForgetTags()
    ns.FindUpgrades(function(result) got = result end)
    check(got.noPlan == "no SecondOpinion" and #got.list == 0 and ns.UpgradeTag(101) == nil, "without SecondOpinion: no upgrades, no marks")
    SecondOpinion_ActivePlan = function() return nil end
    ns.FindUpgrades(function(result) got = result end)
    check(got.noPlan == "no plan", "no plan for this character: nothing")
    SecondOpinion_ActivePlan = function() return { by = "Claude", goals = {} } end
    ns.FindUpgrades(function(result) got = result end)
    check(got.noPlan == "no gear goals", "a plan without gear steps: nothing")
    SecondOpinion_ActivePlan = function() return PLAN end
    ns.ForgetTags()

    -- Looking again only looks at what wasn't settled; the server is asked
    -- for a limited number of unloaded items.
    local infoCalls, asked = 0, 0
    local realInfo = C_Item.GetItemInfo
    C_Item.GetItemInfo = function(id) infoCalls = infoCalls + 1; return realInfo(id) end
    local askedOf, twice = {}, 0
    C_Item.RequestLoadItemDataByID = function(id) asked = asked + 1; if askedOf[id] then twice = twice + 1 end askedOf[id] = true end
    for id = 200000, 200400 do ns.db.latest[ns.RealmKey()][id] = 10 end
    ns.ForgetUpgrades()
    ns.FindUpgrades(function(result) got = result end)
    check(got.waiting >= 401 and asked <= 120, "unloaded items are counted, and the server isn't flooded: asked " .. asked)
    infoCalls = 0
    ns.ForgetUpgrades()
    ns.FindUpgrades(function(result) got = result end)
    check(asked > 120 and asked <= 240 and twice == 0, "the next look asks for the next items, none twice: " .. asked .. ", " .. twice)
    check(infoCalls <= got.waiting + 4, "looking again skips items already settled: " .. infoCalls .. " look-ups for " .. got.waiting .. " waiting")
    for id = 200000, 200400 do ns.db.latest[ns.RealmKey()][id] = nil end
    C_Item.GetItemInfo, C_Item.RequestLoadItemDataByID = realInfo, nil
    ns.ForgetUpgrades()

    -- The tab.
    check(ns.H.View("gear") and ns.H.View("gear").build and ns.H.View("gear").show, "the Upgrades tab is built")
    Fire("AUCTION_HOUSE_SHOW")
    RunAfters()
    ns.H.ShowTab("gear")
    RunAfters()
    local shownText = {}
    for _, f in ipairs(Frames()) do
        local item = rawget(f, "item")
        if item and f.__shown then
            local name, wear = rawget(f, "name"), rawget(f, "wear")
            shownText[#shownText + 1] = tostring(name and name.__text) .. " " .. tostring(wear and wear.__text or "")
        end
    end
    local all = table.concat(shownText, " | ")
    check(ns.H.Current() == "gear" and all:find("Main hand: item level 22+", 1, true) and all:find("(you wear 19)", 1, true) and all:find("Ironforge Maul", 1, true)
        and all:find("Best buy for your other slots", 1, true) and all:find("Chest|r  Shiny Tunic", 1, true),
        "the tab lists the plan's goals, what meets each, then the other slots: " .. all:sub(1, 900))
    check(ns.ErrorText():find(": 0 errors", 1, true), "and nothing went wrong: " .. ns.ErrorText())
    -- 1.17.0: without a plan, the best buy for every slot, by talents and gold.
    do
        SecondOpinion_ActivePlan = nil
        local realMoney, realInstant, realContainer, realScan = GetMoney, C_Item.GetItemInfoInstant, C_Container, JunkMateScan
        local money = 30000
        GetMoney = function() return money end
        local store = ns.db.latest[ns.RealmKey()]
        local function Best(max, mode, bags)
            ns.priceVersion = (ns.priceVersion or 0) + 1   -- as every read and search does
            ns.ForgetUpgrades()
            ns.FindUpgrades(function(result) got = result end, true)
            got.settled = true   -- some of the test's other items never load
            local by = {}
            for _, row in ipairs(ns.BestBuys(got, max, mode, bags)) do by[row.word] = row end
            return by
        end
        local by = Best(nil, "biggest")
        check(got.noPlan == "no SecondOpinion" and #got.list == 0, "no plan: nothing under a plan's name")
        check(by["Main hand"].state == "buy" and by["Main hand"].item.name == "Ironforge Maul" and by["Main hand"].item.goal == nil, "the biggest upgrade, without a plan")
        check(by["Chest"].state == "buy" and by["Chest"].item.name == "Shiny Tunic" and by["Ring"].item.name == "Tiny Ring", "every slot has its best buy")
        check(by["Neck"].state == "none" and by["Ring 2"] == nil, "none for sale says so; rings are one line: " .. by["Neck"].state .. " waiting " .. got.waiting)
        check(ns.UpgradeTag(101) == nil, "and the Buy list's marks stay the plan's")
        got.settled = nil
        local neck
        for _, row in ipairs(ns.BestBuys(got, nil, "value")) do if row.word == "Neck" then neck = row end end
        check(got.waiting > 0 and neck.state == "wait", "while items load: still looking, not none")
        by = Best(30000, "biggest")
        check(by["Main hand"].item.name == "Cheap Maul", "within your gold, as good for less: " .. tostring(by["Main hand"].item and by["Main hand"].item.name))
        by = Best(5000, "biggest")
        check(by["Main hand"].state == "level" and by["Main hand"].item.name == "Big Maul" and not by["Main hand"].dear, "too dear now, cheap in two levels: the cheap one")
        local big = store[103]
        store[103] = nil
        by = Best(5000, "biggest")
        store[103] = big
        check(by["Main hand"].state == "over" and by["Main hand"].item.name == "Cheap Maul", "too dear: the cheapest upgrade, and from what")
        -- Value: the cheapest that does most of the best one's good.
        INFO[109] = { "Good Maul", 2, 24, 18, "INVTYPE_2HWEAPON", 2, 5 }
        STATS["item:109"] = { ITEM_MOD_STRENGTH_SHORT = 9, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 11.5 }
        store[109] = 15000
        by = Best(nil, "value")
        check(by["Main hand"].item.name == "Good Maul" and by["Main hand"].top.name == "Ironforge Maul", "best value: nearly as good, for less: " .. by["Main hand"].item.name)
        by = Best(nil, "biggest")
        check(by["Main hand"].item.name == "Ironforge Maul" and by["Main hand"].top == nil, "biggest: the best one")
        -- What it costs in the end: a vendor pays part of it back.
        INFO[114], STATS["item:114"], store[114] = { "Gilded Maul", 2, 24, 18, "INVTYPE_2HWEAPON", 2, 5 }, STATS["item:109"], 16000
        SELL[114] = 9000
        ns.ForgetUpgrades(true); ns.ForgetUpgrades(true)
        by = Best(nil, "value")
        local gilded = by["Main hand"].item
        check(gilded.name == "Gilded Maul" and gilded.price == 16000, "real cost: 1.6 gold less 90 silver back beats 1.5 gold: " .. gilded.name)
        local real, back = ns.RealCost(gilded)
        check(real == 7000 and back == 9000, "real cost: what's left after the vendor")
        check(Best(15500, "value")["Main hand"].item.name ~= "Gilded Maul", "real cost: what you pay now still has to be within your limit")
        check(Best(nil, "biggest")["Main hand"].item.name == "Ironforge Maul", "real cost: the biggest upgrade is still the biggest")
        SELL[114] = nil
        ns.ForgetUpgrades(true); ns.ForgetUpgrades(true)
        by = Best(nil, "value")
        check(by["Main hand"].item.name == "Good Maul" and ns.RealCost(by["Main hand"].item) == nil, "real cost: a vendor pays nothing: by the price, and nothing said")
        check(ns.RealCost({ price = 100, sell = 40 }) == nil and ns.RealCost({ price = 100, sell = 40, listed = true, priceOther = true }) == nil
            and ns.RealCost(nil) == nil, "real cost: only for what's for sale now, by its own price")
        check(ns.RealCost({ price = 100, sell = 140, listed = true }) == -40, "real cost: a vendor can pay more than it costs")
        INFO[114], store[114] = nil, nil
        ns.ForgetUpgrades(true); ns.ForgetUpgrades(true)
        -- Nothing for now: the first you grow into. Too far ahead: not at all.
        for _, id in ipairs({ 101, 102, 105, 109 }) do store[id] = nil end
        UnitLevel = function() return 24 end
        by = Best(nil, "value")
        check(by["Main hand"].state == "level" and by["Main hand"].item.from == 30, "nothing now: at level 30")
        check(not by["Main hand"].dear and Best(50, "value")["Main hand"].dear, "and whether it's over your limit")
        UnitLevel = function() return 19 end
        by = Best(nil, "value")
        check(by["Main hand"].state == "none", "only a staff a paladin can't use: none you can wear")
        INFO[113], STATS["item:113"] = { "Bent Mace", 1, 5, 1, "INVTYPE_2HWEAPON", 2, 5 }, { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 1 }
        store[113] = 5
        by = Best(nil, "value")
        store[113] = nil
        check(by["Main hand"].state == "nothing", "gear for sale, none better: " .. by["Main hand"].state)
        UnitLevel = function() return 20 end
        -- As good in your bags: no need to buy.
        store[105], store[109] = 20000, 15000
        C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end, GetContainerItemLink = function() return "item:101:mine" end }
        INFO["item:101:mine"], STATS["item:101:mine"] = INFO[101], STATS["item:101"]
        by = Best(nil, "value", ns.BagUpgrades(got))
        check(by["Main hand"].state == "bag" and by["Main hand"].item.name == "Ironforge Maul", "better in your bags: says so")
        C_Container = realContainer
        -- A two-hander stays: no one-hander for it, nothing beside it.
        INFO[110] = { "Sharp Sword", 3, 30, 15, "INVTYPE_WEAPON", 2, 7 }
        INFO[111] = { "Big Shield", 3, 30, 15, "INVTYPE_SHIELD", 4, 6 }
        STATS["item:110"] = { ITEM_MOD_STRENGTH_SHORT = 30, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 30 }
        STATS["item:111"] = { ITEM_MOD_STRENGTH_SHORT = 30 }
        store[110], store[111] = 10, 10
        C_Item.GetItemInfoInstant = function(id)
            local number = type(id) == "string" and tonumber(id:match("item:(%d+)")) or id
            local i = INFO[id] or INFO[number]
            if i then return number or 1, "", "", i[5], "icon", i[6], i[7] end
        end
        by = Best(nil, "biggest")
        check(by["Main hand"].item.name == "Dear Maul" or by["Main hand"].item.name == "Good Maul", "no one-hander in a two-hander's place: " .. by["Main hand"].item.name)
        check(by["Off hand"].state == "hands", "and the off hand says why: " .. by["Off hand"].state)
        store[110], store[111] = nil, nil
        -- Frost Damage is nothing to a warlock; fire and shadow are.
        do
            _G.STAT_FROST_TEST_DAMAGE_DONE = "Frost Damage"
            local lock = ns.SpecWeights("WARLOCK/demonology")
            check(ns.StatKind("STAT_FROST_TEST_DAMAGE_DONE") == "frost" and ns.StatKind("ITEM_MOD_SPELL_POWER_SHORT") == "spell", "a school's damage is its own kind")
            _G.ITEM_MOD_SPELL_DAMAGE_DONE_X = "Shadow Damage"
            check(ns.StatKind("ITEM_MOD_SPELL_DAMAGE_DONE_X") == "shadow", "by the game's words when the key doesn't say")
            _G.ITEM_MOD_SPELL_DAMAGE_DONE_X = nil
            check(lock.frost == nil and lock.shadow == lock.spell and lock.fire == lock.spell and lock.spell > 0, "Demonology: fire and shadow")
            check(ns.SpecWeights("MAGE/frost").frost and not ns.SpecWeights("MAGE/frost").fire, "a Frost mage: frost")
            STATS.frosty, STATS.powery, STATS.shady = { ITEM_MOD_FROST_DAMAGE_DONE = 6 }, { ITEM_MOD_SPELL_POWER_SHORT = 2 }, { ITEM_MOD_SHADOW_DAMAGE_DONE = 6 }
            local frosty = ns.GearCompare("frosty", "INVTYPE_CHEST", { [5] = "powery" }, "WARLOCK", "WARLOCK/demonology")
            check(frosty.verdict == "worse" and frosty.gain < 0, "Frost Damage for Spell Power is a loss: " .. frosty.verdict)
            check(ns.GearCompare("shady", "INVTYPE_CHEST", { [5] = "powery" }, "WARLOCK", "WARLOCK/demonology").verdict == "better", "Shadow Damage is a gain")
            check(ns.GearCompare("frosty", "INVTYPE_CHEST", {}, "WARLOCK", "WARLOCK/demonology").gain == 0, "and worth nothing in an empty slot")
        end
        -- What the game marks red (a profession, an untrained weapon) isn't offered.
        do
            local realTips = C_TooltipInfo
            local red, white, needs = { r = 1, g = 0.125, b = 0.125 }, { r = 1, g = 1, b = 1 }, nil
            C_TooltipInfo = { GetHyperlink = function(link)
                local mine = link:find("item:105", 1, true) or link:find("item:103", 1, true)
                return { lines = { { leftText = "Name", leftColor = white }, { leftText = mine and needs or "Two-Hand", leftColor = mine and needs and red or white } } }
            end }
            store[109] = nil
            needs = "Requires Engineering (245)"
            ns.ForgetUpgrades(true)
            check(Best(nil, "biggest")["Main hand"].state ~= "buy", "needs a profession you don't have: not offered")
            needs = nil
            ns.ForgetUpgrades(true)
            check(Best(nil, "biggest")["Main hand"].item.name == "Dear Maul", "nothing red: offered")
            store[105], needs = nil, "Requires Level 30"
            UnitLevel = function() return 22 end
            check(Best(nil, "biggest")["Main hand"].state == "level", "a level you'll reach isn't a reason: " .. Best(nil, "biggest")["Main hand"].state)
            UnitLevel = function() return 20 end
            store[105], store[109] = 20000, 15000
            C_TooltipInfo = realTips
        end
        -- A random ending: judged by its own stats, at its own price.
        INFO[112] = { "Plain Belt", 2, 20, 15, "INVTYPE_WAIST", 4, 3 }
        STATS["item:112"] = {}
        store[112], store["112:777"], store["112:888"] = 500, 4000, 500
        local realGetInfo, realStats = C_Item.GetItemInfo, C_Item.GetItemStats
        C_Item.GetItemInfo = function(id)
            local key = type(id) == "string" and ns.VersionKey(112, id)
            if key then return key == "112:777" and "Plain Belt of Strength" or "Plain Belt of the Owl", "|cff1eff00|H" .. id .. "|h[x]|h|r", 2, 20, 15, "", "", 1, "INVTYPE_WAIST", "icon", 0, 4, 3 end
            return realGetInfo(id)
        end
        C_Item.GetItemStats = function(link)
            local key = ns.VersionKey(112, link)
            if key == "112:777" then return { ITEM_MOD_STRENGTH_SHORT = 8 } end
            if key == "112:888" then return { ITEM_MOD_INTELLECT_SHORT = 1 } end
            return realStats(link)
        end
        by = Best(nil, "biggest")
        check(by["Waist"].item and by["Waist"].item.name == "Plain Belt of Strength" and by["Waist"].item.price == 4000,
            "the ending that suits you, at that ending's price: " .. tostring(by["Waist"].item and by["Waist"].item.name))
        check(ns.db.upgradeCheck.read == 2 and ns.db.upgradeCheck.blank == 0, "it notes whether the game gave the endings' stats")
        C_Item.GetItemInfo, C_Item.GetItemStats, C_Item.GetItemInfoInstant = realGetInfo, realStats, realInstant
        store[112], store["112:777"], store["112:888"] = nil, nil, nil
        -- Gone since the last read: not offered.
        local junkWas = JunkMateDB
        local seen, prices = {}, {}
        for id = 300000, 300060 do seen[id], prices[id] = time() - 10, 5 end
        prices[108], seen[108] = 10, time() - 90000
        prices[104], seen[104] = 50, time() - 5
        JunkMateDB = { auction = { [ns.RealmKey()] = { prices = prices, seen = seen, lastScan = time() - 20 } } }
        local kept108, kept104 = store[108], store[104]
        store[108], store[104] = nil, nil
        by = Best(nil, "value")
        check(by["Ring"].state == "buy" and by["Chest"].state ~= "buy", "only what the last read still had: " .. by["Chest"].state)
        JunkMateScan = { reading = true }
        check(ns.ListedSince() == nil, "half way through a read, nothing counts as gone")
        JunkMateDB, JunkMateScan = junkWas, realScan
        store[108], store[104] = kept108, kept104
        -- The limit, a step at a time.
        ns.db.upgradeMax = nil
        local max, kind = ns.UpgradeMax()
        check(max == 30000 and kind == "all", "starts at all you have")
        check(ns.StepUpgradeMax(-1) and ns.UpgradeMax() == 20000, "less: 2 gold")
        check(ns.StepUpgradeMax(1) and select(2, ns.UpgradeMax()) == "all", "more: all you have")
        check(ns.StepUpgradeMax(1) and ns.UpgradeMax() == nil and not ns.StepUpgradeMax(1), "more: any price, and no further")
        for _ = 1, 20 do ns.StepUpgradeMax(-1) end
        check(ns.UpgradeMax() == 1000 and not ns.StepUpgradeMax(-1), "down to 10 silver, and no further")
        money = 500
        check(ns.UpgradeMax() == 500, "never more than you have")
        money = 30000
        -- The tab without a plan.
        store[101], store[105] = 50000, 20000
        ns.db.upgradeMax, ns.db.upgradeMode = nil, "biggest"
        local function Tab()
            ns.priceVersion = (ns.priceVersion or 0) + 1
            ns.ForgetUpgrades()
            ns.H.ShowTab("gear")
            for _ = 1, 60 do RunAfters() end   -- until it stops looking again
            local out = {}
            for _, f in ipairs(Frames()) do
                local item = rawget(f, "item")
                if item and f.__shown and (item.best or item.head) then
                    out[#out + 1] = tostring(f.name.__text) .. " " .. tostring(f.price and f.price.__text or "")
                end
            end
            return table.concat(out, " | ")
        end
        local text = Tab()
        check(text:find("Main hand|r  Good Maul", 1, true) and text:find("Neck: none for sale", 1, true) and text:find("free SecondOpinion addon", 1, true),
            "the tab without a plan: a line per slot, why one is empty, and what SecondOpinion adds: " .. text:sub(1, 600))
        -- The game goes quiet for a long time: the page says so and keeps
        -- trying, and finishes when the answers come.
        do
            local realFind, realAfter, waits, waiting, looks = ns.FindUpgrades, C_Timer.After, {}, 500, 0
            ns.FindUpgrades = function(done, ...)
                looks = looks + 1
                return realFind(function(result)
                    local copy = {}
                    for key, value in pairs(result) do copy[key] = value end
                    copy.waiting = waiting
                    done(copy)
                end, ...)
            end
            C_Timer.After = function(delay, fn) waits[#waits + 1] = delay; return realAfter(delay, fn) end
            local function Says(words)
                for _, f in ipairs(Frames()) do
                    local said = rawget(f, "__text")
                    if type(said) == "string" and f.__shown and said:find(words, 1, true) then return true end
                end
                return false
            end
            ns.ForgetUpgrades()
            ns.H.ShowTab("gear")
            for _ = 1, 20 do RunAfters() end
            check(Says("500 items still loading"), "quiet: loading at first")
            for _ = 1, 400 do RunAfters() end
            check(Says("waiting for the game: 500 items to go"), "quiet: says what it waits for, never as if it's done")
            local before = looks
            waits = {}
            for _ = 1, 60 do RunAfters() end
            local slow = false
            for _, delay in ipairs(waits) do if delay == 10 then slow = true end check(delay ~= 1.5, "quiet: no quick looks") end
            check(looks > before and slow, "quiet: still looking, less often: " .. (looks - before))
            waiting = 0
            for _ = 1, 60 do RunAfters() end
            check(not Says("items to go") and not Says("items still loading"), "quiet: done when the answers come")
            before = looks
            for _ = 1, 30 do RunAfters() end
            check(looks == before, "quiet: and then it stops looking")
            ns.FindUpgrades, C_Timer.After = realFind, realAfter
        end
        ns.StepUpgradeMax(-1); ns.StepUpgradeMax(-1); ns.StepUpgradeMax(-1)
        text = Tab()
        check(text:find("from|r ", 1, true), "over the limit: from what: " .. text:sub(1, 300))
        check(ns.ErrorText():find(": 0 errors", 1, true), "and nothing went wrong there: " .. ns.ErrorText())
        store[109], ns.db.upgradeMax, ns.db.upgradeMode = nil, nil, nil
        check(ns.ShortMoney(27581) == ns.MoneyText(27600) and ns.ShortMoney(9990) == ns.MoneyText(9990)
            and ns.ShortMoney(1234567) == ns.MoneyText(1240000) and ns.ShortMoney(20000) == ns.MoneyText(20000), "a price that fits its column, never less than it costs")
        -- Pressing one: found without your filters, and what it costs now.
        do
            local H, api, filters = ns.H, C_AuctionHouse, ns.db.houseFilters
            local rows, asked = {}, nil
            C_AuctionHouse = setmetatable({
                GetBrowseResults = function() return rows end, HasFullBrowseResults = function() return true end,
                IsThrottledMessageSystemReady = function() return true end,
                SendBrowseQuery = function(query) asked = query end,
                GetItemKeyInfo = function(key) return { itemName = key.itemSuffix == 1 and "Knife of Magic" or "Knife of the Bear", quality = 2, iconFileID = 1 } end,
            }, { __index = api })
            local said
            local realSay = H.Say
            H.Say = function(text) if text ~= "" then said = text end end
            local function Row(ending, price) return { itemKey = { itemID = 777, itemLevel = 5, itemSuffix = ending, battlePetSpeciesID = 0 }, totalQuantity = 1, minPrice = price } end
            local function Press(list)
                said = nil
                H.SearchFor("Knife of Magic", 777, nil, { key = "777:5", price = 2139 })
                rows = list
                Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
                RunAfters()
            end
            ns.db.houseFilters = { on = {}, low = 5, high = 10 }
            Press({ Row(1, 9990) })
            check(asked and asked.minLevel == 0 and asked.maxLevel == 0, "a level filter doesn't hide what you asked for")
            check(ns.db.houseFilters.low == 5 and ns.db.houseFilters.high == 10, "and your filters are kept")
            check(said and said:find("^Now ") and said:find("was ", 1, true), "the price changed: says so: " .. tostring(said))
            local each, listed = ns.NowPrice("777:5", time() - 100)
            check(each == 9990 and listed == true, "and Upgrades uses the new one: " .. tostring(each))
            Press({ Row(1, 2139) })
            check(said and not said:find("was ", 1, true), "the same price: nothing special: " .. tostring(said))
            Press({ Row(2, 500) })
            check(said == "Gone. These are other versions.", "only other endings left: " .. tostring(said))
            Press({})
            check(said == "Gone since prices were read.", "none at all: " .. tostring(said))
            check(select(2, ns.NowPrice("777:5", time() - 100)) == false, "and Upgrades drops it")
            asked = nil
            H.Search("knife")
            check(asked and asked.minLevel == 5 and asked.maxLevel == 10, "your own search uses your filters again")
            H.Say, C_AuctionHouse, ns.db.houseFilters = realSay, api, filters
            ns.live = {}
        end
        -- 1.19.0: for another of your characters.
        do
            local H, day = ns.H, 86400
            local function Rows()
                local out = {}
                for _, f in ipairs(Frames()) do
                    local item = rawget(f, "item")
                    if item and f.__shown and f:IsVisible() and (item.char or item.best or item.gift or item.group or item.switch) then out[#out + 1] = f end
                end
                return out
            end
            local function Find(words)
                for _, f in ipairs(Rows()) do if tostring(f.name.__text):find(words, 1, true) then return f end end
            end
            local function Labelled(words)
                for _, f in ipairs(Frames()) do
                    local label = rawget(f, "label")
                    if label and f:IsVisible() and tostring(label.__text):find(words, 1, true) then return f end
                end
            end
            local function Click(f) f.__scripts.OnClick(f); for _ = 1, 8 do RunAfters() end end
            local faction = UnitFactionGroup and UnitFactionGroup("player")
            local charsWas, mailWas, glanceWas = ns.db.chars, MailMateDB, AltGlanceDB
            AltGlanceDB, MailMateDB = nil, nil
            ns.db.chars = {
                ["Player-11-0042"] = { name = "Benno", classFile = "PALADIN", level = 20, faction = faction, seen = time(), spec = "PALADIN/retribution" },
                ["Player-11-0077"] = { name = "Smash", classFile = "WARRIOR", level = 18, faction = faction, seen = time() - 2 * day, spec = "WARRIOR/arms", gear = { [16] = "str:mace" } },
                ["Player-11-0088"] = { name = "Newbie", classFile = "MAGE", level = 3, faction = faction, seen = time() - day },
                ["Player-22-0099"] = { name = "Elsewhere", classFile = "MAGE", level = 9, faction = faction, seen = time(), gear = {} },
            }
            local smash
            for _, char in ipairs(ns.MyCharacters()) do if char.name == "Smash" then smash = char end end
            check(smash and smash.seen == time() - 2 * day, "for: a character comes with when they were last seen")
            store[101], store[105], store[109] = 50000, 20000, 15000
            -- Yours and theirs, asked for at once: each gets its own answer.
            ns.priceVersion = (ns.priceVersion or 0) + 1
            ns.ForgetUpgrades(true)
            local mine, theirs
            ns.FindUpgrades(function(result) mine = result end, true)
            ns.FindUpgrades(function(result) theirs = result end, true, smash)
            for _ = 1, 30 do RunAfters() end
            check(mine and mine.who == nil and mine.me.name == "Benno", "for: yours stays yours")
            check(theirs and theirs.who == "Player-11-0077" and theirs.level == 18 and #theirs.goals == 0 and theirs.gear[16] == "str:mace", "for: theirs by their level and gear, with no plan")
            theirs.settled = true
            local by = {}
            for _, row in ipairs(ns.BestBuys(theirs, nil, "biggest")) do by[row.word] = row end
            check(by["Main hand"].state == "buy" and by["Main hand"].item.name == "Ironforge Maul", "for: their best buy: " .. by["Main hand"].state)
            check(by["Chest"].state == "buy" and by["Chest"].item.result.empty, "for: an empty slot of theirs is filled, whatever you wear")
            -- A two-hander chosen: nothing for the other hand, and not in the total.
            do
                local function Item(slot, link, price) return { buy = true, listed = true, price = price, slot = slot, gain = 5, link = link, name = link } end
                local instantWas = C_Item.GetItemInfoInstant
                C_Item.GetItemInfoInstant = function(link) return 1, "", "", link == "item:101" and "INVTYPE_2HWEAPON" or "INVTYPE_SHIELD" end
                local both = { found = { Item(16, "item:101", 10), Item(17, "item:104", 5) }, gear = {}, settled = true }
                check(ns.BestBuys(both, nil, "biggest")[1].state == "buy" and ns.BestBuys(both, nil, "biggest")[2].state == "above", "for: a two-hander and a shield aren't both offered")
                check(ns.BestBuys(both, 7, "biggest")[2].state == "buy", "for: over the limit it isn't chosen, so the shield is")
                C_Item.GetItemInfoInstant = instantWas
                local text = ns.CompareText({ small = 0, stats = { { text = "+5 A", up = true }, { text = "+1 B", up = true }, { text = "-9 C" , up = false } } }, true)
                check(text:find("+5 A.-%-9 C.-%+1 B") ~= nil, "for: a loss comes before the small gains: " .. text)
                local realFor = H.TipFor
                local red, white = { r = 1, g = 0.1, b = 0.1 }, { r = 1, g = 1, b = 1 }
                H.TipFor = function() return { level = 18 } end
                check(ns.PaintLine(1, "Two-Hand", red).g == 1 and ns.PaintLine(1, "Requires Level 18", red).g == 1, "for: your red isn't theirs")
                check(ns.PaintLine(1, "Requires Level 19", white).g < 0.2, "for: a level they don't have yet is")
                H.TipFor = function() end
                check(ns.PaintLine(1, "Two-Hand", red) == red, "for: shopping for yourself: the game's own")
                H.TipFor = realFor
            end
            -- An empty slot: what they can use, most useful first, and nothing else.
            _G.STAT_FROST_TEST_DAMAGE_DONE = "Frost Damage"
            STATS.hood = { STAT_FROST_TEST_DAMAGE_DONE = 10, ITEM_MOD_STAMINA_SHORT = 8, ITEM_MOD_STRENGTH_SHORT = 1 }
            local hood = ns.GearCompare("hood", "INVTYPE_HEAD", {}, "PALADIN", "PALADIN/retribution")
            local words = ns.CompareText(hood)
            check(not words:find("Frost", 1, true) and hood.small == 1 and hood.stats[1].text == "+1 Strength", "for: Frost Damage isn't a gain for a paladin: " .. words)
            -- What the words rule out; the red is about you.
            local realTips, needs = C_TooltipInfo, nil
            C_TooltipInfo = { GetHyperlink = function() return { lines = { { leftText = "Two-Hand", leftColor = { r = 1, g = 0.1, b = 0.1 } }, { leftText = needs or "" } } } end }
            local function Main()
                ns.ForgetUpgrades(true)
                ns.FindUpgrades(function(result) theirs = result end, true, smash)
                for _ = 1, 30 do RunAfters() end
                theirs.settled = true
                for _, row in ipairs(ns.BestBuys(theirs, nil, "biggest")) do if row.word == "Main hand" then return row.state end end
            end
            check(Main() == "buy", "for: a weapon you haven't trained may be theirs")
            needs = "Requires Engineering (245)"
            check(Main() ~= "buy", "for: one that needs a profession isn't offered")
            needs = "Requires Level 18"
            check(Main() == "buy", "for: a level isn't a profession")
            C_TooltipInfo = realTips
            -- Your bags: only what can be mailed.
            local bound = true
            C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end, GetContainerItemLink = function() return "item:101:mine" end,
                GetContainerItemInfo = function() return { isBound = bound, itemID = 101 } end }
            check(next(ns.BagUpgrades(theirs)) == nil, "for: what's bound to you isn't for them")
            bound = false
            check(ns.BagUpgrades(theirs)[16].name == "Ironforge Maul", "for: what isn't bound could be")
            C_Container = realContainer

            -- The page, start to finish.
            ns.db.chars["Player-11-0088"].seen = time() - day - 60
            ns.db.upgradeMax = nil
            money = 100000
            ns.ForgetUpgrades(true)
            H.ShowTab("gear")
            for _ = 1, 8 do RunAfters() end
            local forButton = Labelled("For: you")
            check(forButton and forButton.__shown and H.TipFor(101) == nil, "for: starts with you")
            -- "What to look for": every spec has a page, in plain words.
            do
                local empty, long
                for key in pairs(ns.STAT_PRIORITY) do
                    local guide, skip = ns.StatGuide(key)
                    if not guide or #guide < 5 or #skip == 0 then empty = key end
                    for index, stat in ipairs(guide or {}) do
                        if not (stat.word and stat.does) then empty = key .. " " .. stat.kind end
                        if #stat.word + #stat.does > 62 then long = key .. " " .. stat.kind end
                        if index > 1 and stat.weight > guide[index - 1].weight then empty = key .. " order" end
                    end
                end
                check(not empty and not long, "why: a full page for every spec: " .. tostring(empty or long))
                local function Stat(key, kind) for index, stat in ipairs((ns.StatGuide(key))) do if stat.kind == kind then return stat, index end end end
                check(Stat("PALADIN/retribution", "hit").enough == nil and Stat("PALADIN/protection", "hit").enough == "8%", "why: the guide's (1%) isn't a cap, (8%) is")
                check(Stat("WARRIOR/arms", "hit").enough == "8%" and Stat("WARRIOR/protection", "defense").enough == "440" and Stat("ROGUE/combat", "expertise").enough == "6.5%"
                    and Stat("SHAMAN/enhancement", "hit").enough == "8%" and Stat("WARLOCK/affliction", "hit").enough == "12%" and Stat("MAGE/frost", "hit").enough == "11-12%", "why: how much is enough")
                check(Stat("SHAMAN/elemental", "str").leveling and Stat("DRUID/feral", "expertise") and not Stat("DRUID/feral", "dodge"), "why: leveling only; the guide's own names")
                check(ns.StatSheet("WARLOCK/destruction")[1].words:find("Spell Damage, Fire Damage", 1, true) and Stat("PALADIN/holy", "crit").does:find("heals", 1, true), "why: in the spec's own terms")
                check(Stat("WARRIOR/fury", "ap") and Stat("WARRIOR/arms", "ap"), "why: Attack Power counts where Strength does")
                STATS.power, STATS.plain = { ITEM_MOD_SPELL_POWER_SHORT = 10 }, { ITEM_MOD_SPIRIT_SHORT = 1 }
                check(ns.GearCompare("power", "INVTYPE_CHEST", { [5] = "plain" }, "PALADIN", "PALADIN/holy").verdict == "better", "why: Spell Power counts for a healer")
                local whyButton = Labelled("What to look for")
                check(whyButton and whyButton.allowed ~= false, "why: a button")
                Click(whyButton)
                check(Find("Look for") and Find("Look for").name.__text:find("Strength", 1, true) and Find("Skip").name.__text:find("Spirit, Healing", 1, true) and not Find("Main hand") and #Rows() <= 5, "why: the stats, for you")
                check(Labelled("Back to upgrades") and Labelled("For: you").allowed == false and Labelled("Look again").allowed == false, "why: one way on: back")
                check(Find("Also good").item.group and Find("Also good").padIndex, "why: the cursor can stop on each, to scroll")
                H.RefreshGear(); for _ = 1, 8 do RunAfters() end
                check(Find("Look for") and not Find("Main hand"), "why: loading items don't take the page away")
                do
                    local most = 0
                    for key in pairs(ns.STAT_PRIORITY) do
                        local sheet, guide = ns.StatSheet(key)
                        local count = 0
                        for index, group in ipairs(sheet) do count = count + #(group.stats or {}); if index == 1 then most = math.max(most, #group.stats) end end
                        if count ~= #guide then most = 99 end
                    end
                    check(most == 6, "why: never more than six to look for, and none lost: " .. most)
                    check(ns.StatSheet("WARRIOR/protection")[2].words:find("Dodge, Block Value", 1, true), "why: the rest are also good")
                end
                do
                    local real = C_Item.GetItemStats
                    local set = { a = { ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = 3 }, b = { ITEM_MOD_SPELL_POWER_SHORT = 2, RESISTANCE2_NAME = 5 } }
                    C_Item.GetItemStats = function(link) return set[link] or real(link) end
                    local r = ns.GearCompare("a", "INVTYPE_CHEST", { [5] = "b" }, "WARLOCK", "WARLOCK/demonology")
                    C_Item.GetItemStats = real
                    check(#r.stats == 1 and r.stats[1].text == "+1 Spell Damage" and r.verdict == "better", "spell: one line, added up: " .. tostring(r.stats[1] and r.stats[1].text) .. " " .. #r.stats)
                    check(r.minor and #r.minor == 1 and r.minor[1]:find("^5 "), "minor: a small loss is named: " .. tostring(r.minor and r.minor[1]))
                    check(not ns.CompareText(r, true):find("small", 1, true) and ns.CompareText(r):find("small", 1, true), "minor: not in the narrow column")
                    -- An item with endings is never judged by its plain number.
                    local store, judged = ns.db.latest[ns.RealmKey()], {}
                    store[7777], store["7777:12719"] = 50, 90
                    local info = C_Item.GetItemInfo
                    C_Item.GetItemInfo = function(id) judged[tostring(id)] = true return info(id) end
                    ns.priceVersion = (ns.priceVersion or 0) + 1
                    ns.ForgetUpgrades(true)
                    ns.FindUpgrades(function() end, true)
                    RunAfters()
                    C_Item.GetItemInfo = info
                    local ending
                    for id in pairs(judged) do if id:find("^item:7777:") then ending = true end end
                    check(ending and not judged["7777"], "endings: the ending is judged, not the plain number")
                    store[7777], store["7777:12719"] = nil, nil
                    -- Look again: a find the game has to load once more stays.
                    ns.priceVersion = ns.priceVersion + 1
                    ns.ForgetUpgrades(true)
                    local first, again
                    ns.FindUpgrades(function(result) first = result end, true)
                    RunAfters()
                    C_Item.GetItemInfo = function() return nil end
                    for round = 1, 2 do
                        ns.ForgetUpgrades(true)
                        ns.FindUpgrades(function(result) again = result end, true)
                        RunAfters()
                        check(#first.found > 0 and #again.found == #first.found and again.waiting > 0,
                            "again: finds stay while they load, round " .. round .. ": " .. #first.found .. " then " .. #again.found)
                    end
                    C_Item.GetItemInfo = info
                    -- Not loaded: asked for, never looked up; not for sale: neither.
                    do
                        local list, junk = ns.db.latest[ns.RealmKey()], JunkMateDB
                        for id = 210000, 210700 do list[id] = 10 end
                        local looks, asks, realNow = 0, {}, ns.NowPrice
                        C_Item.GetItemInfo = function(id) if tonumber(id) and tonumber(id) >= 210000 then looks = looks + 1 end return info(id) end
                        C_Item.IsItemDataCachedByID = function(id) return id < 210000 end
                        C_Item.RequestLoadItemDataByID = function(id) asks[#asks + 1] = id end
                        ns.NowPrice = function(key, since)
                            if tonumber(key) and tonumber(key) > 210600 then return 10, false, 1 end
                            return realNow(key, since)
                        end
                        ns.priceVersion = ns.priceVersion + 1
                        ns.ForgetUpgrades(true)
                        local slow
                        ns.FindUpgrades(function(result) slow = result end, true)
                        RunAfters()
                        local gone = false
                        for _, id in ipairs(asks) do if id > 210600 then gone = true end end
                        check(looks == 300 and #asks > 0 and #asks <= 120 and not gone, "load: few asked, 300 looked up, none that's gone: " .. looks .. ", " .. #asks)
                        check(slow.waiting >= 601 and slow.waiting < 701, "load: only what's for sale is waited for: " .. slow.waiting)
                        for _ = 1, 2 do ns.ForgetUpgrades(); ns.FindUpgrades(function(result) slow = result end, true); RunAfters() end
                        check(looks == 601, "load: the others get their turn, once each: " .. looks)
                        local log = ns.db.upgradeLoad
                        check(log[#log].why.item >= 601 and log[#log].asked > 0, "load: what they wait for is noted")
                        C_Item.GetItemInfo = info
                        -- Something in your bags the game hasn't loaded (it
                        -- stopped the whole page, 28 Dec 2026), and its tooltip.
                        do
                            local bags = C_Container
                            C_Item.IsItemDataCachedByID = function() return false end
                            C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end, GetContainerItemLink = function() return "item:101:mine" end,
                                GetContainerItemInfo = function() return { isBound = false } end }
                            local okBags, bagWhy = pcall(ns.BagUpgrades, slow)
                            local okTag, tagWhy = pcall(ns.UpgradeTag, 101)
                            C_Container = bags
                            check(okBags and okTag, "bags: an item not loaded yet stops nothing: " .. tostring(bagWhy) .. " " .. tostring(tagWhy))
                        end
                        C_Item.IsItemDataCachedByID, C_Item.RequestLoadItemDataByID, ns.NowPrice, C_Item.GetItemInfo = nil, nil, realNow, info
                        for id = 210000, 210700 do list[id] = nil end
                        ns.priceVersion = ns.priceVersion + 1
                        ns.ForgetUpgrades(true)
                    end
                    -- The next visit: nothing is loaded, but what each item is
                    -- was kept.
                    do
                        local tip, tipInfo = {}, C_TooltipInfo
                        C_TooltipInfo = { GetHyperlink = function(link) return { lines = tip[tonumber(tostring(link):match("item:(%d+)"))] or { { leftText = "Plain" } } } end }
                        local other = { key = "Player-1-0000000A", name = "Somebody", classFile = "PALADIN", level = 28, spec = "PALADIN/retribution", gear = {} }
                        local function Find(char)
                            local got
                            ns.priceVersion = ns.priceVersion + 1
                            ns.ForgetUpgrades(true); ns.ForgetUpgrades(true)
                            ns.FindUpgrades(function(result) got = result end, true, char)
                            for _ = 1, 5 do RunAfters() end
                            local names = {}
                            for _, item in ipairs(got.found) do names[#names + 1] = item.name .. ":" .. tostring(item.gain) .. ":" .. tostring(item.price) .. ":" .. tostring(item.from) .. ":" .. item.slot .. ":" .. ns.CompareText(item.result) end
                            table.sort(names)
                            return table.concat(names, "|"), got, #names
                        end
                        -- (the game's lookup that needs nothing loaded)
                        local instantReal = C_Item.GetItemInfoInstant
                        C_Item.GetItemInfoInstant = function(id)
                            local number = type(id) == "string" and tonumber(id:match("item:(%d+)")) or id
                            local i = INFO[id] or INFO[number]
                            if i then return number, "", "", i[5], "icon", i[6], i[7] end
                        end
                        ns.db.itemFacts = nil
                        local before, _, many = Find(other)
                        local mine = Find()
                        check(many > 1 and next(ns.db.itemFacts.items), "facts: kept: " .. many)
                        -- Another visit is another list of what was judged.
                        local function Visit() other.gear = {}; other.level = other.level + 1; Find(other); other.level = other.level - 1 end
                        local realStats, asks = C_Item.GetItemStats, 0
                        C_Item.IsItemDataCachedByID = function() return false end
                        C_Item.RequestLoadItemDataByID = function() asks = asks + 1 end
                        C_Item.GetItemInfo = function() return nil end
                        C_Item.GetItemStats = function() return nil end
                        Visit()
                        asks = 0
                        local after, result = Find(other)
                        local unknown, seenKey = 0, {}
                        for _, list in ipairs({ ns.db.latest[ns.RealmKey()], ns.db.history[ns.RealmKey()] or {} }) do
                            for key in pairs(list) do
                                if not seenKey[key] and not ns.db.itemFacts.items[key] then unknown = unknown + 1 end
                                seenKey[key] = true
                            end
                        end
                        for _, key in ipairs({ 101, 103, 104, 105, 106 }) do
                            check(ns.db.itemFacts.items[key], "facts: gear is known: " .. key)
                        end
                        check(after == before, "facts: the same finds with nothing loaded: " .. after:sub(1, 300) .. " / " .. before:sub(1, 300))
                        check(result.waiting <= unknown, "facts: only new items are waited for: " .. result.waiting .. " of " .. unknown)
                        -- Yours: the game is asked about what looks better.
                        C_Item.GetItemStats = realStats
                        local own, ownResult = Find()
                        check(ownResult.waiting > 0, "facts: for you the finds are still checked with the game")
                        C_Item.GetItemStats = function() return nil end
                        -- Kept before 1.22.0, without what a vendor pays: still
                        -- shown, and the game is asked for it once more.
                        do
                            local whole = {}
                            for key, text in pairs(ns.db.itemFacts.items) do whole[key] = text; ns.db.itemFacts.items[key] = text:gsub(",?%$=%d+", "") end
                            check(whole[105] and whole[105]:find("$=", 1, true) and not ns.db.itemFacts.items[105]:find("$", 1, true), "facts: what a vendor pays is kept: " .. tostring(whole[105]))
                            local same, older = Find(other)
                            check(same == before, "facts: older ones find the same: " .. same:sub(1, 200))
                            check(older.waiting > unknown, "facts: older ones: what's worth it is asked for again")
                            for key, text in pairs(whole) do ns.db.itemFacts.items[key] = text end
                            check(select(2, Find(other)).waiting <= unknown, "facts: and only once")
                        end
                        -- What it needs is kept as well.
                        for key, text in pairs(ns.db.itemFacts.items) do ns.db.itemFacts.items[key] = text:gsub("^(%d+;%d+;%d+);%-;", "%1;Requires Engineering (100);") end
                        local none = Find(other)
                        check(none == "", "facts: what needs a profession stays out: " .. none:sub(1, 200))
                        -- A new build of the game: from the start.
                        local realBuild = GetBuildInfo
                        GetBuildInfo = function() return "1.60.9", "99999" end
                        local _, fresh = Find(other)
                        check(next(ns.db.itemFacts.items) == nil and ns.db.itemFacts.build == "99999" and fresh.waiting > 0, "facts: a new build forgets them")
                        GetBuildInfo = realBuild
                        C_Item.GetItemInfoInstant = instantReal
                        ns.db.itemFacts = nil
                        C_Item.IsItemDataCachedByID, C_Item.RequestLoadItemDataByID, C_Item.GetItemStats, C_Item.GetItemInfo, C_TooltipInfo = nil, nil, realStats, info, tipInfo
                        ns.priceVersion = ns.priceVersion + 1
                        ns.ForgetUpgrades(true); ns.ForgetUpgrades(true)
                    end
                    -- Over the limit now, or cheap and soon: the cheap one.
                    local over = { slot = 5, buy = true, listed = true, price = 20000, gain = 9, link = "x", from = 1 }
                    local soon = { slot = 5, buy = true, listed = true, price = 600, gain = 5, link = "y", from = 12, soon = true }
                    for _, row in ipairs(ns.BestBuys({ found = { over, soon }, gear = {}, level = 10 }, 10000, "biggest")) do
                        if row.slot == 5 then check(row.state == "level" and row.item == soon and not row.dear, "limit: cheap and soon before over the limit: " .. tostring(row.state)) end
                    end
                    ns.priceVersion = ns.priceVersion + 1
                    ns.ForgetUpgrades(true)
                end
                -- The hints say what A does: on the cheat sheet it only goes back, said once.
                local does = H.View("gear").does
                local a, b = does(Find("Look for").item)
                check(a == "Back to upgrades" and b == a, "does: A and B both go back")
                local pads, combat, now = ns.PadHints.PadUI, InCombatLockdown, ns.PadHints.Current
                ns.PadHints.PadUI, InCombatLockdown = function() return true end, function() return false end
                ns.PadHints.Current = function() return Find("Look for"), true end
                local line = ns.PadHints.Line(H.Frame(), { a = a, close = b })
                check(not line:find("{A}", 1, true) and line:find("{B} Back to upgrades", 1, true), "does: said once: " .. line)
                check(ns.PadHints.Line(H.Frame(), { a = "Switch", close = b }):find("{A} Switch", 1, true), "does: anything else by its name")
                ns.PadHints.PadUI, InCombatLockdown, ns.PadHints.Current = pads, combat, now
                check(does({ char = {} }) == "Shop for them" and does({ best = "buy" }) == "Find it on Buy" and does({ gift = {} }) == "Look for another" and does({ switch = {} }) == "Switch" and does(nil) == nil, "does: each line")
                -- What each stat does, as the cursor comes to its line.
                local realTip, said = H.Tip, {}
                local function Fake()
                    local tip = {}
                    for _, name in ipairs({ "SetText", "AddLine", "First" }) do tip[name] = function(_, text) said[#said + 1] = tostring(text) end end
                    tip.SetItemByID = function() said[#said + 1] = "ITEM" .. tostring(H.rowTip) end
                    tip.SetHyperlink = tip.SetItemByID
                    return tip
                end
                H.Tip = function(_, fill) said = {}; fill(Fake()) end
                Find("Look for").__scripts.OnEnter(Find("Look for"))
                check(table.concat(said, "\n"):find("Strength|r: more weapon damage; a shield blocks more", 1, true), "why: the strip says what each does")
                Find("Skip").__scripts.OnEnter(Find("Skip"))
                Click(Find("Look for"))
                Find("Main hand").__scripts.OnEnter(Find("Main hand"))
                local all = table.concat(said, "\n")
                check(all:find("Good for Retribution:", 1, true) and (all:find("You give up:", 1, true) or all:find("Nothing given up", 1, true) or all:find("Nothing worn there", 1, true)), "gives: an item says what it gives and takes: " .. all)
                check(said[1] == "ITEMtrue" and H.rowTip == nil and said[3]:find("Good for", 1, true) and select(2, all:gsub("Good for", "")) == 1, "gives: first of all, and not twice")
                do
                    local item = Find("Main hand").item
                    local sell, best, listed, price = item.sell, item.best, item.listed, item.price
                    item.listed, item.price = true, 5000
                    local function Says(back) item.sell = back; Find("Main hand").__scripts.OnEnter(Find("Main hand")); return table.concat(said, "\n") end
                    check(Says(2000):find("Real cost " .. ns.MoneyText(3000) .. ":|r a vendor pays " .. ns.MoneyText(2000) .. " when you sell it later.", 1, true), "real cost: said on the strip: " .. Says(2000))
                    check(Says(6000):find("Costs nothing in the end:|r a vendor pays " .. ns.MoneyText(6000), 1, true), "real cost: a vendor pays it all back")
                    check(not Says(0):find("vendor", 1, true) and not Says(nil):find("vendor", 1, true), "real cost: nothing back, nothing said")
                    item.best = "bag"
                    check(not Says(2000):find("Real cost", 1, true), "real cost: not for what's yours already")
                    item.sell, item.best, item.listed, item.price = sell, best, listed, price
                end
                H.Tip = realTip
                local gives, takes = ns.GainLoss({ stats = { { text = "+4 Intellect", up = true, kind = "int" }, { text = "-2 Stamina", up = false, kind = "sta" }, { text = "no shield", up = false },
                    { text = "+1 A", up = true }, { text = "+1 B", up = true }, { text = "+1 C", up = true } } }, "PRIEST/shadow")
                check(gives == "+4 Intellect (mana, crits), +1 A, +1 B and 1 more" and takes == "2 Stamina (health), the shield", "gives: in plain words: " .. gives .. " / " .. takes)
                check(Find("Main hand") and not Find("Skip") and Labelled("What to look for"), "why: a press goes back to the upgrades")
                Click(Labelled("What to look for"))
                check(H.View("gear").back() == true and not H.View("gear").back(), "why: B goes back, then on out")
                for _ = 1, 8 do RunAfters() end
                -- For another character: theirs.
                Click(Labelled("For: you")); check(Labelled("What to look for").allowed == false, "why: not while choosing"); Click(Find("Smash"))
                Click(Labelled("What to look for"))
                check(Find("Skip") and Find("Skip").name.__text:find("Intellect, Spirit", 1, true), "why: about the one you shop for")
                H.ShowTab("buy"); H.ShowTab("gear"); for _ = 1, 8 do RunAfters() end
                check(Labelled("What to look for") and not Find("Skip"), "why: a new visit starts with the upgrades")
                -- Talents not known: says what to do.
                local was = ns.db.chars["Player-11-0077"].spec
                ns.db.chars["Player-11-0077"].spec = nil
                H.ShowTab("buy"); H.ShowTab("gear"); for _ = 1, 8 do RunAfters() end
                Click(Labelled("For: ")); Click(Find("Smash"))
                check(H.GearFor() and H.GearFor().spec == nil, "why: a character whose talents aren't known")
                Click(Labelled("What to look for"))
                check(not Find("Look for") and not Find("Main hand"), "why: unknown talents: no guess")
                check(H.View("gear").back() and Find("Main hand"), "why: and back again")
                ns.db.chars["Player-11-0077"].spec = was
                H.ShowTab("buy"); H.ShowTab("gear"); for _ = 1, 8 do RunAfters() end
                if H.GearFor() then Click(Labelled("For: Smash")); Click(Find("You (Benno)")) end
            end
            -- The build says one thing, the points spent another: say so, one press switches.
            do
                local realSpec = { ns.MySpec() }
                local tmWas = TalentMateCharDB
                TalentMateCharDB = { build = "paladin-prot-leveling" }
                local realTabs, realInfo, realTraits = GetNumTalentTabs, GetTalentTabInfo, C_ClassTalents
                C_ClassTalents = nil
                local points = { Holy = 0, Protection = 3, Retribution = 8 }
                GetNumTalentTabs = function() return 3 end
                GetTalentTabInfo = function(tab) local name = ({ "Holy", "Protection", "Retribution" })[tab]; return name, 1, points[name] end
                local hit, exp = 3, 0
                GetCombatRatingBonus, GetHitModifier, GetSpellHitModifier = function() return 0 end, function() return hit end, function() return 9 end
                GetExpertise, UnitDefenseSkill = function() return exp, 0, 0 end, function() return 95, 5 end
                ns.ForgetSpec()
                check(ns.MySpec() == "PALADIN/protection", "path: the build you follow, first")
                local choice = ns.PathChoice()
                check(choice and choice.spent == "PALADIN/retribution" and not choice.bySpent, "path: your points say another")
                H.ShowTab("buy"); H.ShowTab("gear"); for _ = 1, 8 do RunAfters() end
                Click(Labelled("What to look for"))
                local switch
                for _, f in ipairs(Frames()) do local item = rawget(f, "item"); if item and item.switch and f.__shown then switch = f end end
                check(switch and switch.name.__text:find("Retribution", 1, true) and switch.padIndex == #Rows(), "path: the page says so, last")
                check(not Find("For raid bosses"), "have: nothing about raid bosses at level 20")
                local realLevel = UnitLevel
                UnitLevel = function() return 60 end
                H.View("gear").back(); Click(Labelled("What to look for"))
                local goals = Find("For raid bosses").name.__text
                check(goals:find("Hit chance 3% of 8%", 1, true) and goals:find("Defense 100 of 440", 1, true) and goals:find("Expertise 0% of 6.5%", 1, true), "have: at 60, how much of what's enough: " .. goals)
                UnitLevel = realLevel
                for _, f in ipairs(Frames()) do local item = rawget(f, "item"); if item and item.switch and f.__shown then switch = f end end
                Click(switch)
                check(ns.MySpec() == "PALADIN/retribution" and Find("Skip") and not Find("Skip").name.__text:find("Stamina", 1, true) and ns.db.chars["Player-11-0042"].bySpent == true, "path: one press goes by your points")
                check(ns.db.chars["Player-11-0042"].spec == "PALADIN/retribution" and ns.db.chars["Player-11-0042"].have.hit == 3, "path: tooltips and your other characters follow; what you have is kept")
                ns.RecordCharacter(); ns.ForgetSpec()
                check(ns.MySpec() == "PALADIN/retribution", "path: kept for this character")
                for _, f in ipairs(Frames()) do local item = rawget(f, "item"); if item and item.switch and f.__shown then switch = f end end
                Click(switch)
                check(ns.MySpec() == "PALADIN/protection" and not ns.db.chars["Player-11-0042"].bySpent, "path: and back")
                points.Protection = 8; ns.ForgetSpec()
                check(ns.PathChoice() == nil, "path: a tie isn't a disagreement")
                points.Protection, points.Retribution = 0, 0
                check(ns.PathChoice() == nil and ns.MySpec() == "PALADIN/protection", "path: no points yet: nothing to say")
                local function Have(value, spec, kind) for _, stat in ipairs((ns.StatGuide(spec))) do if stat.kind == (kind or "hit") then return ns.StatHave(stat, value and { [kind or "hit"] = value }) end end end
                check(select(2, Have(8, "WARRIOR/arms")) == true and Have(8, "WARRIOR/arms") == "8%, enough", "have: enough says so")
                check(Have(11.5, "MAGE/frost") == "11.5% of 11-12%" and Have(3, "WARLOCK/affliction") == "12% from gear" and Have(nil, "ROGUE/combat") == "enough at 8%", "have: a range, a goal from gear only, and not known")
                check(ns.StatsNow("PALADIN/holy").hit == 9 and ns.StatsNow("HUNTER/survival").hit == nil, "have: spells for a healer; what the game won't say is left out")
                GetHitModifier = function() error("no") end
                check(ns.StatsNow("PALADIN/protection").hit == nil and ns.StatsNow("PALADIN/protection").defense == 100, "have: a failing call only loses that one")
                GetCombatRatingBonus, GetHitModifier, GetSpellHitModifier, GetExpertise, UnitDefenseSkill = nil, nil, nil, nil, nil
                GetNumTalentTabs, GetTalentTabInfo, C_ClassTalents, TalentMateCharDB = realTabs, realInfo, realTraits, tmWas
                ns.ForgetSpec()
                check(ns.MySpec() == realSpec[1], "path: as before")
                H.ShowTab("buy"); H.ShowTab("gear"); for _ = 1, 8 do RunAfters() end
            end
            forButton = Labelled("For: you")
            Click(forButton)
            check(Find("You (Benno)") and Find("Smash") and Find("Newbie") and not Find("Elsewhere"), "for: a press lists your characters here")
            check(Find("Smash").change.__text:find("Arms, level 18", 1, true) and Find("Smash").price.__text == "2 days ago", "for: with what's known of each: " .. tostring(Find("Smash").price.__text))
            check(not Labelled("Look again") or not Labelled("Look again").allowed, "for: the other buttons wait")
            check(Find("Newbie").price.__text:find("log in once", 1, true), "for: and who has to be played first")
            Click(Find("Newbie"))
            check(H.GearFor() == nil and Find("Newbie"), "for: one whose gear isn't known can't be chosen yet")
            check(H.View("gear").back() == true and not Find("Newbie") and not H.View("gear").back(), "for: B goes back to the list, then on out")
            for _ = 1, 8 do RunAfters() end
            Click(Labelled("For: you"))
            Click(Find("Smash"))
            check(H.GearFor() and H.GearFor().name == "Smash" and Labelled("For: Smash") and Find("Main hand"), "for: chosen: their list")
            check(H.TipFor(101).name == "Smash" and ns.ForYouLines(101, "item:101", H.GearFor())[1][1] == "For Smash", "for: and the tips are about them")
            -- Buying one: theirs, until they have it.
            local realSearch, was = H.SearchFor, nil
            H.SearchFor = function(_, _, _, w) was = w end
            Click(Find("Main hand"))
            H.SearchFor = realSearch
            check(was and was.gift and was.gift.char.name == "Smash" and was.gift.slot == 16, "for: an item is searched for in their name")
            local gift = ns.AddGift(was.gift.char, { id = was.gift.id, name = was.gift.name, slot = 16 })
            check(#AuctionMate_ForMail() == 1 and AuctionMate_ForMail()[1].to == "Player-11-0077", "for: MailMate is told")
            H.ShowTab("buy"); H.ShowTab("gear")
            for _ = 1, 8 do RunAfters() end
            check(H.GearFor() and H.GearFor().name == "Smash" and Find("Main hand").price.__text:find("in your mail", 1, true), "for: still theirs after the Buy tab, and it says it's bought")
            local realCount = C_Item.GetItemCount
            C_Item.GetItemCount = function() return 1 end
            check(ns.GiftState(gift) == "bags", "for: in your bags")
            -- Without MailMate: said once at a mailbox.
            local said = #PRINTED
            ns.giftMail.__scripts.OnEvent(ns.giftMail, "MAIL_SHOW")
            ns.giftMail.__scripts.OnEvent(ns.giftMail, "MAIL_SHOW")
            check(#PRINTED == said + 1 and PRINTED[#PRINTED]:find("is for Smash", 1, true), "for: a mailbox says who it's for, once")
            C_Item.GetItemCount = realCount
            -- Two presses let it go again.
            Click(Find("Main hand"))
            check(#AuctionMate_ForMail() == 1, "for: one press only asks")
            Click(Find("Main hand"))
            check(#AuctionMate_ForMail() == 0 and Find("Main hand").item.best == "buy", "for: the second looks for another")
            -- They have it: forgotten. Too old: forgotten.
            ns.AddGift({ key = "Player-11-0042", name = "Benno" }, { id = 101, name = "Ironforge Maul", slot = 16 })
            C_Item.GetItemCount = function() return 1 end
            ns.GotGifts("Player-11-0042")
            check(#ns.db.gifts == 0, "for: done once they have it")
            C_Item.GetItemCount = realCount
            ns.AddGift(smash, { id = 101, name = "Ironforge Maul", slot = 16 }).at = time() - 40 * day
            check(#AuctionMate_ForMail() == 0, "for: and after a month")
            -- Only the characters you have: the game's own names for the account.
            do
                local now, account = 100, {}
                local realTime = GetTime
                GetTime = function() return now end
                local function Twice() ns.CheckAccount(); now = now + 10; return ns.CheckAccount() end
                local function Has(name) for _, char in ipairs(ns.MyCharacters()) do if char.name == name then return true end end return false end
                ns.db.chars["Player-11-0077"].fullName = "Smash Wolf"
                ns.db.chars["Player-11-0088"].fullName = "Newbie Wolf"
                ns.AddGift({ key = "Player-11-0088", name = "Newbie" }, { id = 101, name = "Ironforge Maul", slot = 16 })
                check(not Twice() and Has("Newbie"), "yours: a client that can't say: nobody goes")
                Enum.AutoCompleteEntryFlag = { AccountCharacter = 128 }
                C_AutoComplete = { IsRecognizedName = function(name) return account[name] == true end, GetAutoCompleteResults = function() return {} end }
                check(not Twice() and Has("Newbie") and Has("Smash"), "yours: the game knows none of them: not believed")
                account["Smash Wolf"] = true
                ns.CheckAccount()
                check(Has("Smash") and Twice() ~= nil and not Has("Newbie"), "yours: a deleted one goes by itself")
                check(ns.db.accountCheck.known == 1 and ns.db.accountCheck.unknown == 1, "yours: what the game said is noted")
                account["Newbie Wolf"] = true
                check(ns.CheckAccount() == true and Has("Newbie"), "yours: known to the game again: back")
                account["Newbie Wolf"] = nil
                Twice()
                check(not Has("Newbie"), "yours: and gone again")
                check(ns.db.chars["Player-11-0088"] and #ns.db.gifts == 1, "yours: a late name loses nothing for a minute")
                now = now + 61; ns.CheckAccount()
                check(ns.db.chars["Player-11-0088"] == nil and #ns.db.gifts == 0, "yours: then the record and gifts are erased")
                AltGlanceDB = { chars = { ["Player-11-0088"] = { name = "Newbie", classFile = "MAGE", level = 3, seen = 50 } } }
                check(not Has("Newbie"), "yours: AltGlance's old record doesn't bring them back")
                AltGlanceDB = nil
                -- Played after all: back, and never taken off again.
                local realGuid = UnitGUID
                UnitGUID = function() return "Player-11-0088" end
                ns.RecordCharacter()
                UnitGUID = realGuid
                check(Has("Benno") and ns.db.chars["Player-11-0088"].keep, "yours: playing them brings them back for good")
                ns.db.chars["Player-11-0088"] = nil
                -- Noted by an older version: only the first name is known.
                ns.db.chars["Player-11-0077"].fullName = nil
                ns.db.chars["Player-11-0066"] = { name = "Oldie", classFile = "MAGE", level = 5, faction = faction, seen = time() - day }
                C_AutoComplete.GetAutoCompleteResults = function(text)
                    local out = {}
                    for name in pairs(account) do if name:lower():sub(1, #text) == text:lower() then out[#out + 1] = { name = name } end end
                    return out
                end
                Twice()
                check(Has("Smash") and not Has("Oldie"), "yours: a first name is enough to tell")
                ns.db.chars["Player-11-0066"] = nil
                -- Your only other character, deleted: a minute, and only when the game knows you.
                account = {}
                ns.db.chars["Player-11-0042"].fullName = "Benno Wolf"
                now = now + 100; Twice(); now = now + 100
                check(not ns.CheckAccount() and Has("Smash"), "yours: an only other one stays while the game knows nobody")
                ns.db.known["Player-11-0077"] = time() - 90000   -- known until yesterday
                now = now + 100; ns.CheckAccount(); now = now + 10
                check(ns.CheckAccount() == false and Has("Smash"), "yours: not after a few seconds")
                now = now + 60
                check(ns.CheckAccount() == true and not Has("Smash"), "yours: after a minute it goes")
                ns.db.absent = {}
                -- MailMate saw it first.
                MailMateDB = { absent = { ["Player-11-0077"] = time() } }
                check(not Has("Smash"), "yours: what MailMate found out counts here too")
                MailMateDB = nil
                C_AutoComplete, Enum.AutoCompleteEntryFlag, GetTime = nil, nil, realTime
                ns.db.absent = nil
            end
            -- The next visit starts with you.
            H.View("gear").hide()
            check(H.GearFor() == nil, "for: the next visit starts with you")
            check(ns.ErrorText():find(": 0 errors", 1, true), "for: nothing went wrong: " .. ns.ErrorText())
            ns.db.chars, MailMateDB, AltGlanceDB, ns.db.gifts = charsWas, mailWas, glanceWas, nil
            store[109] = nil
            H.ShowTab("gear")
        end
        GetMoney = realMoney
        ns.ForgetUpgrades()
    end
    Fire("AUCTION_HOUSE_CLOSED")
    SecondOpinion_ActivePlan = nil

    UnitGUID, UnitLevel, UnitClass, UnitName, C_Item.GetItemInfo, C_Item.GetItemStats, GetInventoryItemLink,
        GetNumTalentTabs, GetTalentTabInfo, C_ClassTalents = unpack(saved, 1, 10)
    TalentMateCharDB = nil
    ns.ForgetSpec(); ns.ForgetUpgrades()
end

-- 1.6.6: never a step back for your path.
do
    local w = { str = 5, agi = 2, int = 1 }
    check(ns.FitsPath({ ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_INTELLECT_SHORT = 5 }, { ITEM_MOD_STRENGTH_SHORT = 3 }, w, 4, 3, "INVTYPE_HAND") == false,
        "less of your main stat: never an upgrade")
    check(ns.FitsPath({ ITEM_MOD_STRENGTH_SHORT = 4 }, { ITEM_MOD_STRENGTH_SHORT = 3 }, w, 4, 3, "INVTYPE_HAND") == true, "more Strength: fine")
end

-- 1.8.0: the auction price on item tooltips, never twice.
do
    local saved, savedAuctionator = JunkMateDB, Auctionator
    JunkMateDB, Auctionator = nil, nil
    local realIsLoaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if C_AddOns then C_AddOns.IsAddOnLoaded = function(name) return false end end
    ns.NotePrice(2592, 1234)
    local lines = {}
    local tip = { AddDoubleLine = function(_, left, right) lines[#lines + 1] = left .. " | " .. right end, Show = function() end,
        GetOwner = function() return { count = 5 } end }
    ns.AddPriceLine(tip, { id = 2592 })
    check(#lines == 1 and lines[1]:find("^Auction %(") and lines[1]:find(" each, ", 1, true) and lines[1]:find(" for 5", 1, true),
        "an item with a price gets an Auction line, with the stack's worth: " .. tostring(lines[1]))
    lines = {}
    ns.AddPriceLine(tip, { id = 999999 })
    check(#lines == 0, "no price, no line")
    if C_AddOns then C_AddOns.IsAddOnLoaded = function(name) return name == "JunkMate" end end
    ns.AddPriceLine(tip, { id = 2592 })
    check(#lines == 0, "with JunkMate installed it shows the price, not AuctionMate")
    if C_AddOns then C_AddOns.IsAddOnLoaded = function(name) return false end end
    SlashCmdList.AUCTIONMATE("tooltip")
    ns.AddPriceLine(tip, { id = 2592 })
    check(#lines == 0 and ns.db.priceTooltip == false, "/auctionmate tooltip turns it off")
    SlashCmdList.AUCTIONMATE("tooltip")
    if C_AddOns then C_AddOns.IsAddOnLoaded = realIsLoaded end
    JunkMateDB, Auctionator = saved, savedAuctionator
end

-- 1.9.0: full-read prices carry their date, say how old they are, and go
-- after 30 days.
do
    local saved, savedAuctionator = JunkMateDB, Auctionator
    JunkMateDB, Auctionator = nil, nil
    local realIsLoaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if C_AddOns then C_AddOns.IsAddOnLoaded = function() return false end end
    local key = ns.RealmKey()
    local savedLatest, savedAt, savedOld, savedUnknown = ns.db.latest, ns.db.latestAt, ns.db.latestOld, ns.db.latestUnknown
    local savedClock = clock
    ns.db.latest, ns.db.latestAt, ns.db.latestOld, ns.db.latestUnknown = { [key] = { [880001] = 500, [880002] = 70 } }, nil, nil, nil

    -- Undated prices from before 1.9.0: still used, with no age claimed,
    -- and given 30 days from when AuctionMate first finds them.
    local each, source, days, seen = ns.UsualPrice(880001)
    check(each == 500 and source == "AuctionMate" and seen == nil and ns.PriceWord(source, days, false, seen) == "last seen",
        "an undated price is still used, with no age claimed")
    ns.PruneHistory()
    check(ns.db.latestUnknown[key] == clock and ns.db.latest[key][880001] == 500, "pruning dates undated prices from now")

    -- A full read: dated, and what it no longer finds is kept under the day
    -- it was last seen (undated prices not seen again are let go).
    check(ns.StoreFullRead({ [880001] = 480.4 }) == 1, "a full read is stored")
    check(ns.db.latest[key][880001] == 480 and ns.db.latest[key][880002] == nil and ns.db.latestAt[key] == clock
        and ns.db.latestUnknown[key] == nil, "it replaces the last read and is dated")
    each, source, days, seen = ns.UsualPrice(880001)
    check(each == 480 and seen == clock and ns.PriceWord(source, days, false, seen) == "last seen", "a read from today: just last seen")
    clock = clock + 86400
    check(ns.StoreFullRead({ [880003] = 10 }) == 1, "a read a day later")
    each, source, days, seen = ns.UsualPrice(880001)
    check(each == 480 and ns.PriceWord(source, days, false, seen) == "last seen yesterday",
        "an item not listed any more keeps its price, last seen yesterday: " .. ns.PriceWord(source, days, false, seen))
    clock = clock + 11 * 86400
    each, source, days, seen = ns.UsualPrice(880003)
    check(each == 10 and ns.PriceWord(source, days, true, seen) == "Last seen 11 days ago",
        "an old read says how old: " .. ns.PriceWord(source, days, true, seen))

    -- The tooltip line says it too.
    local lines = {}
    local tip = { AddDoubleLine = function(_, left, right) lines[#lines + 1] = left .. " | " .. right end, Show = function() end }
    ns.AddPriceLine(tip, { id = 880003 })
    check(lines[1] and lines[1]:find("Auction (last seen 11 days ago)", 1, true), "the tooltip says how old: " .. tostring(lines[1]))

    -- Past 30 days: not used, and pruned away.
    clock = clock + 20 * 86400
    check(ns.UsualPrice(880003) == nil and ns.UsualPrice(880001) == nil, "prices more than 30 days old aren't used")
    ns.PruneHistory()
    check(ns.db.latest[key] == nil and ns.db.latestOld[key] == nil, "and are pruned away")

    -- A short read: its silly prices don't replace recent ones.
    do
        ns.db.latest, ns.db.latestAt, ns.db.latestOld, ns.db.readItems, ns.db.readShort = {}, nil, nil, nil, nil
        local whole = {}
        for i = 1, 400 do whole[700000 + i] = 50 end
        local _, short = ns.StoreFullRead(whole)
        check(not short and ns.db.readItems[key] == 400, "short read: how many items a read has is kept")
        clock = clock + 3600
        local few = { [700001] = 250000, [700002] = 20, [799999] = 7 }
        _, short = ns.StoreFullRead(few)
        check(short and ns.UsualPrice(700001) == 50, "short read: a silly price doesn't replace a recent one")
        check(ns.UsualPrice(700002) == 20 and ns.UsualPrice(799999) == 7 and ns.UsualPrice(700300) == 50, "short read: a lower price and a new one count, the rest stay")
        clock = clock + 3600
        ns.StoreFullRead(few)
        check(ns.UsualPrice(700001) == 50, "short read: nor the second time")
        clock = clock + 3600
        _, short = ns.StoreFullRead(few)
        check(not short and ns.UsualPrice(700001) == 250000, "short read: three in a row, and it is that empty")
        ns.StoreFullRead(whole)
        _, short = ns.StoreFullRead({ [700001] = 900 }, true)
        check(short and ns.UsualPrice(700001) == 50, "cut off: only a part, so the same")
        -- One left from before this version goes, once.
        local day = math.floor(clock / 86400)
        local bad, left = {}, {}
        for i = 1, 100 do bad[i] = 250000 end
        for i = 101, 500 do left[i] = 50 end
        ns.db.latest, ns.db.latestAt, ns.db.latestOld, ns.db.readItems = { [key] = bad }, { [key] = clock }, { [key] = { [day - 1] = left } }, nil
        ns.PruneHistory()
        check(ns.UsualPrice(5) == nil and ns.UsualPrice(200) == 50, "old short read: its prices go, the others stay")
        ns.db.latest, ns.db.latestAt, ns.db.latestOld, ns.db.readItems = { [key] = left }, { [key] = clock }, { [key] = { [day - 1] = bad } }, nil
        ns.PruneHistory()
        check(ns.UsualPrice(200) == 50 and ns.db.readItems[key] == 400, "old short read: a whole read loses nothing")
        ns.db.latest, ns.db.latestAt, ns.db.latestOld, ns.db.readItems, ns.db.readShort = {}, {}, {}, nil, nil
    end

    -- Undated prices go 30 days after they were first found undated.
    ns.db.latest[key] = { [880004] = 9 }
    ns.db.latestAt[key] = nil
    ns.PruneHistory()
    check(ns.UsualPrice(880004) == 9, "a newly found undated price is used")
    clock = clock + 31 * 86400
    check(ns.UsualPrice(880004) == nil, "but not 30 days on")
    ns.PruneHistory()
    check(ns.db.latest[key] == nil and ns.db.latestUnknown[key] == nil, "and then it's pruned")

    -- Searched prices on one day say their age too; several days stay "usual".
    ns.NotePrice(880005, 300)
    clock = clock + 3 * 86400
    each, source, days, seen = ns.UsualPrice(880005)
    check(each == 300 and ns.PriceWord(source, days, false, seen) == "last seen 3 days ago", "one searched day says its age")
    check(ns.PriceWord("AuctionMate", 4, false, clock - 9 * 86400) == "usual (over 4 days)", "a usual price has no age")

    clock = savedClock
    ns.db.latest, ns.db.latestAt, ns.db.latestOld, ns.db.latestUnknown = savedLatest, savedAt, savedOld, savedUnknown
    if C_AddOns then C_AddOns.IsAddOnLoaded = realIsLoaded end
    JunkMateDB, Auctionator = saved, savedAuctionator
end

-- 1.9.0: /auctionmate off silences the tooltip lines; Auctionator alone
-- keeps "Usable by".
do
    local saved, savedAuctionator, savedLines = JunkMateDB, Auctionator, ns.UsableByLines
    JunkMateDB, Auctionator = nil, nil
    local realIsLoaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if C_AddOns then C_AddOns.IsAddOnLoaded = function() return false end end
    ns.NotePrice(2592, 1234)
    ns.UsableByLines = function() return { { "Usable by: Tankie", 1, 1, 1 } } end
    ns.db.usableByAll = true   -- the test items are white
    local lines = {}
    local tip = { AddDoubleLine = function(_, left, right) lines[#lines + 1] = left .. " | " .. right end,
        AddLine = function(_, text) lines[#lines + 1] = text end, Show = function() end }
    local function Both() lines = {}; ns.AddPriceLine(tip, { id = 2592 }); ns.AddUsableBy(tip, { id = 2592 }); return table.concat(lines, " / ") end
    check(Both():find("^Auction") and Both():find("Usable by: Tankie", 1, true), "on: both tooltip lines")
    SlashCmdList.AUCTIONMATE("off")
    check(Both() == "" and PRINTED[#PRINTED]:find("tooltip lines", 1, true), "off: no tooltip lines at all")
    SlashCmdList.AUCTIONMATE("on")
    Auctionator = {}
    check(Both() == "Usable by: Tankie", "with Auctionator: its price, but still Usable by")
    Auctionator = nil
    PRINTED = PRINTED or {}
    local from = #PRINTED + 1
    SlashCmdList.AUCTIONMATE("help")
    local help, errorsLines = {}, 0
    for i = from, #PRINTED do
        help[#help + 1] = PRINTED[i]
        if PRINTED[i]:find("/auctionmate errors", 1, true) then errorsLines = errorsLines + 1 end
    end
    help = table.concat(help, "\n")
    check(errorsLines == 1, "the help lists /auctionmate errors once: " .. errorsLines)
    check(help:find("SecondOpinion plan", 1, true) and not help:find("beats what you wear", 1, true), "Upgrades is the plan's gear goals")
    ns.UsableByLines = savedLines
    ns.db.usableByAll = false
    if C_AddOns then C_AddOns.IsAddOnLoaded = realIsLoaded end
    JunkMateDB, Auctionator = saved, savedAuctionator
end

-- 1.11.0: full "Usable by" lines only on blue gear and better (and on
-- anything at the auction house); green and white gear gets at most one
-- "Upgrade for" line naming your other characters.
do
    local savedLines, savedInfo, savedBetter = ns.UsableByLines, C_Item.GetItemInfo, ns.BetterFor
    local quality = { [8001] = 2, [8002] = 3, [8003] = 4, [8004] = 1 }
    C_Item.GetItemInfo = function(id) return "Gear", "link", quality[id] end
    ns.UsableByLines = function() return { { "Usable by: Tankie", 1, 1, 1 }, { " Tankie", 1, 1, 1 } } end
    local better = { "you", "Tankie" }
    ns.BetterFor = function() return better end
    ns.ForgetBetter()
    local lines = {}
    local tip = { AddLine = function(_, text) lines[#lines + 1] = text end, AddDoubleLine = function(_, l) lines[#lines + 1] = l end }
    local function Show(id) lines = {}; ns.AddUsableBy(tip, { id = id }); return table.concat(lines, " / ") end
    check(Show(8001) == "Upgrade for Tankie", "a green: one short line, only your other characters: " .. Show(8001))
    better = { "you" }
    check(Show(8004) == "", "a white that's only better for you: nothing (the game compares it for you)")
    better = nil
    check(Show(8001) == "", "a green no one would wear: nothing")
    check(Show(8002):find("^Usable by: Tankie"), "a blue: the full lines")
    check(Show(8003):find("^Usable by: Tankie"), "a purple: the full lines")
    ns.atAuctionHouse = true
    check(Show(8001):find("^Usable by: Tankie"), "at the auction house: the full lines on a green too")
    ns.atAuctionHouse = false
    ns.db.usableByAll = true
    check(Show(8004):find("^Usable by: Tankie"), "set to all gear: the full lines on a white")
    ns.db.usableByAll = false
    ns.UsableByLines, C_Item.GetItemInfo, ns.BetterFor = savedLines, savedInfo, savedBetter
    ns.ForgetBetter()
end

-- 1.10.0: the "Usable by" lines are kept per item, not worked out again on
-- every tooltip show; a level, gear or talent change starts them afresh.
do
    local savedLines, savedInfo = ns.UsableByLines, C_Item.GetItemInfo
    local made = 0
    ns.db.usableByAll = true   -- the test sword has no quality
    ns.UsableByLines = function(id) made = made + 1; return { { "Usable by: Tankie " .. made, 1, 1, 1 } } end
    C_Item.GetItemInfo = function(id) if id == 7001 then return "Sword", "link" end end
    ns.ForgetBetter()
    local lines = {}
    local tip = { AddLine = function(_, text) lines[#lines + 1] = text end }
    local function Show(id) lines = {}; ns.AddUsableBy(tip, { id = id }); return table.concat(lines, " / ") end
    for _ = 1, 5 do Show(7001) end
    check(made == 1 and Show(7001) == "Usable by: Tankie 1", "five tooltip shows work the lines out once: " .. made)
    ns.ForgetBetter()
    check(Show(7001) == "Usable by: Tankie 2", "new gear or talents: worked out afresh")
    local savedGUID, savedLevel, savedClass, savedName, savedChars = UnitGUID, UnitLevel, UnitClass, UnitName, ns.db.chars
    UnitGUID = function() return "Player-11-0001" end
    UnitLevel = function() return 11 end
    UnitClass = function() return "Warlock", "WARLOCK" end
    UnitName = function() return "Sylvie" end
    ns.RecordCharacter()
    UnitGUID, UnitLevel, UnitClass, UnitName, ns.db.chars = savedGUID, savedLevel, savedClass, savedName, savedChars
    check(Show(7001) == "Usable by: Tankie 3", "a new level (the character recorded again): afresh too")
    NOW = NOW + 31
    check(Show(7001) == "Usable by: Tankie 4", "and kept no longer than 30 seconds")
    ns.UsableByLines = function() made = made + 1; return nil end
    made = 0
    Show(7002); Show(7002)
    check(made == 2, "an item the game hasn't loaded yet isn't kept, so the next look can fill it in")
    made = 0
    C_Item.GetItemInfo = function(id) return "Linen Cloth", "link" end
    Show(7004); Show(7004)
    check(made == 1, "a loaded item with nothing to say is kept as nothing")
    ns.UsableByLines, C_Item.GetItemInfo = savedLines, savedInfo
    ns.db.usableByAll = false
    ns.ForgetBetter()
end

-- ns.Print takes anything (a number, nil), in the suite's chat colour.
do
    local ok = pcall(ns.Print, nil)
    check(ok and PRINTED[#PRINTED] == "|cffd9a066AuctionMate|r: nil", "ns.Print(nil) prints instead of erroring")
    ok = pcall(ns.Print, 5)
    check(ok and PRINTED[#PRINTED] == "|cffd9a066AuctionMate|r: 5", "ns.Print(5) prints the number")
end

-- 1.11.2: two characters with one first name go by their full names, and
-- what you wear isn't offered to anyone.
do
    local savedGlance, savedChars, savedGUID, savedItem = AltGlanceDB, ns.db.chars, UnitGUID, C_Item
    UnitGUID = function() return "Player-91-01" end
    ns.db.chars = {}
    AltGlanceDB = { chars = {
        ["Player-91-01"] = { name = "Bettina", fullName = "Bettina Oakhill", classFile = "WARRIOR", level = 10 },
        ["Player-91-02"] = { name = "Bettina", fullName = "Bettina Oakdale", classFile = "WARRIOR", level = 20 },
        ["Player-91-03"] = { name = "Selma", fullName = "Selma Oakhill", classFile = "DRUID", level = 30 },
    } }
    local names = {}
    for _, char in ipairs(ns.MyCharacters()) do names[char.name] = true end
    check(names["Bettina Oakdale"] and names["Bettina Oakhill"] and names["Selma"], "full names only where a first name is shared")
    AltGlanceDB, ns.db.chars, UnitGUID = savedGlance, savedChars, savedGUID
    local worn, count = true, 1
    C_Item = { IsEquippedItem = function() return worn end, GetItemCount = function() return count end }
    check(ns.OnlyWorn(5), "the one you wear")
    count = 2
    check(not ns.OnlyWorn(5), "a second one in your bags can go to someone")
    worn = false
    check(not ns.OnlyWorn(5), "not worn")
    C_Item = savedItem
end

-- 1.13.0: tooltips never cover the prices, the Buy or Sell panel or the hints.
do
    local H, frame = ns.H, ns.H.Frame()
    check(frame ~= nil, "tips: the window was built")
    local savedShown = frame.__shown
    frame.__shown = true
    local owner, spot, scale
    local side = { __shown = true, IsShown = function(self) return self.__shown end, Hide = function(self) self.__shown = false end,
        GetLeft = function() return 500 end, GetRight = function() return 850 end, GetEffectiveScale = function() return 1 end }
    local other = { IsShown = function() return false end, Hide = function() end }
    local saved = { SetOwner = GameTooltip.SetOwner, UIW = UIParent.GetWidth }
    GameTooltip.shoppingTooltips = { side, other }
    GameTooltip.SetOwner = function(_, o, anchor) owner = o; spot = { anchor } end
    GameTooltip.GetOwner = function() return owner end
    GameTooltip.ClearAllPoints = function() end
    GameTooltip.SetPoint = function(_, ...) spot = { ... } end
    GameTooltip.GetWidth = function() return 440 end
    GameTooltip.SetScale = function(_, value) scale = value end
    local screen, left, right = 1229, 20, 830
    UIParent.GetWidth = function() return screen end
    frame.GetLeft, frame.GetRight = function() return left end, function() return right end
    frame.GetTop, frame.GetHeight = function() return 740 end, function() return 600 end
    local row = { padList = {}, GetTop = function() return 500 end }

    H.Tip(row, function() end)
    check(spot[1] == "TOPLEFT" and spot[2] == frame and spot[3] == "TOPRIGHT" and spot[5] == 0, "tips: beside the window, level with its top for a list")
    check(scale and scale > 0.8 and scale < 1 and 440 * scale <= 1229 - 830 - 6, "tips: a wide one is made to fit beside the window: " .. tostring(scale))
    check(H.OwnTip(GameTooltip), "tips: the window knows the tooltip is its own")
    side.__shown = true
    check(H.KeepClear() == false and not side.__shown, "tips: the Equipped one over the window goes")
    side.__shown = true
    side.GetLeft, side.GetRight = function() return 900 end, function() return 1200 end
    check(H.KeepClear() == true and side.__shown, "tips: with room beside the window it stays")
    side.GetLeft, side.GetRight = function() return 500 end, function() return 850 end
    local savedModified = IsModifiedClick
    IsModifiedClick = function() return true end
    check(H.KeepClear() == true and side.__shown, "tips: Shift asks for it anyway")
    IsModifiedClick = savedModified
    side.GetLeft = function() error("not yet") end
    check(H.KeepClear() == false and not side.__shown, "tips: where it is unknown, the prices come first")

    left, right = 400, 1210
    H.Tip(row, function() end)
    check(spot[1] == "TOPRIGHT" and spot[3] == "TOPLEFT", "tips: window on the right, tooltip on the left")
    left, right = 80, 1140
    H.Tip(row, function() end)
    check(spot[1] == "TOPLEFT" and spot[2] == row and spot[3] == "BOTTOMLEFT", "tips: no room at all: under the row, so its price stays in view")
    row.GetTop = function() return 300 end
    H.Tip(row, function() end)
    check(spot[1] == "BOTTOMLEFT" and spot[3] == "TOPLEFT", "tips: over it in the lower half")
    GameTooltip.__scripts.OnHide(GameTooltip)
    check(not H.OwnTip(GameTooltip), "tips: closed, it's anyone's again")

    -- Shorter lines about your other characters.
    local better = ns.VERDICTS.better
    local function Short(helps)
        local words = {}
        for _, line in ipairs(ns.ShortUsable({ { "Usable by: A, B, C" }, { "None of your characters can use this" }, helps = helps })) do words[#words + 1] = line[1] end
        return table.concat(words, "/")
    end
    check(Short({ better = { "A", "B" }, worse = { "C" }, unknown = {}, later = { "D at 12" } }) == "Better for: A, B", "tips: one line, only who it helps")
    check(Short({ better = { "A" }, worse = {}, unknown = { "E" }, later = {} }) == "Better for: A   Log in once to compare: E", "tips: and who can't be compared yet")
    check(Short({ better = {}, worse = { "C" }, unknown = {}, later = { "D at 12" } }) == "Later: D at 12", "tips: nobody now, somebody later")
    check(Short({ better = {}, worse = { "C" }, unknown = {}, later = {} }) == "No better for your other characters", "tips: nobody at all: it says so")
    check(Short({ better = {}, worse = {}, unknown = {}, later = {} }) == "None of your characters can use this", "tips: nobody can wear it")

    -- What it changes for you, and nothing about others on the Equipped one.
    local info, stats, class, level, worn = C_Item.GetItemInfo, C_Item.GetItemStats, UnitClass, UnitLevel, ns.WornGear
    C_Item.GetItemInfo = function() return "Mallet", "link", 2, 20, 16, "Weapon", "Two-Handed Maces", 1, "INVTYPE_2HWEAPON", 0, 0, 2, 5 end
    C_Item.GetItemStats = function(link)
        return link == "new" and { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 } or { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 2 }
    end
    UnitClass, UnitLevel = function() return "Paladin", "PALADIN" end, function() return 10 end
    ns.WornGear = function() return { [16] = "[Militia Dagger]" } end
    local mySpec = ns.MySpec
    ns.MySpec = nil
    local lines = ns.ForYouLines(1, "new")
    check(lines and lines[1][1] == "For you, at level 16" and lines[1].right == better and lines[2][1]:find("+8", 1, true)
        and lines[3][1] == "instead of Militia Dagger", "tips: what it changes for you, and when you can use it: " .. tostring(lines and lines[1][1]) .. "/" .. tostring(lines and lines[1].right[1]) .. "/" .. tostring(lines and lines[2][1]) .. "/" .. tostring(lines and lines[3] and lines[3][1]))
    UnitClass = function() return "Mage", "MAGE" end
    check(ns.ForYouLines(1, "new") == nil, "tips: nothing for a class that never wears it")
    ns.MySpec = mySpec
    C_Item.GetItemInfo, C_Item.GetItemStats, UnitClass, UnitLevel, ns.WornGear = info, stats, class, level, worn
    local added = 0
    side.AddLine = function() added = added + 1 end
    side.AddDoubleLine = side.AddLine
    ns.atAuctionHouse = true
    local realLines = ns.UsableByLines
    ns.UsableByLines = function() return { { "Usable by: Tankie", 1, 1, 1 } } end
    ns.ForgetBetter()
    ns.AddUsableBy(side, { id = 1 })
    check(added == 0, "tips: no Usable by on what you're already wearing")
    ns.UsableByLines, ns.atAuctionHouse = realLines, false
    ns.ForgetBetter()

    GameTooltip.SetOwner, UIParent.GetWidth, GameTooltip.shoppingTooltips = saved.SetOwner, saved.UIW, nil
    for _, key in ipairs({ "GetOwner", "ClearAllPoints", "SetPoint", "GetWidth", "SetScale" }) do rawset(GameTooltip, key, nil) end
    for _, key in ipairs({ "GetLeft", "GetRight", "GetTop", "GetHeight" }) do rawset(frame, key, nil) end
    frame.__shown = savedShown
end

-- Tips for a new player: one at a time, over the strip, each once.
do
    local H = ns.H
    local hints, frame = ns.PadHints, H.Frame()
    local tips, kept, pad = frame.padTips, ns.db.firstTips, hints.PadUI
    check(type(kept) == "table" and kept.on == true, "tips: they start by themselves for someone new")
    local shown, realSize, height, tab = frame.IsVisible, frame.SetSize, nil, H.tab
    local current, bare = hints.Current, nil
    frame.IsVisible = function() return true end
    frame.SetSize = function(_, _, h) height = h end
    hints.PadUI = function() return false end
    ns.db.firstTips = { on = false, seen = {} }
    H.Layout(); bare = height
    check(not tips.band.__shown and H.stripHeight == 0, "tips: nobody who had the addon before sees one unasked")

    -- Every page has some, short enough, and what they point at is real.
    for _, key in ipairs({ "buy", "sell", "mine", "lists", "gear" }) do
        local list = H.tipPages[key]
        check(type(list) == "table" and #list > 0 and #list <= 3, "tips: the " .. key .. " page has a few")
        local seen = {}
        for _, tip in ipairs(list or {}) do
            check(not seen[tip.id] and tip.id:find(key, 1, true) == 1, "tips: " .. tip.id .. " has a name of its own")
            seen[tip.id] = true
            check(#tip.text <= 130 and (not tip.text:find("{", 1, true) or tip.mouse or tip.padOnly) and not (tip.mouse or ""):find("{", 1, true),
                "tips: " .. tip.id .. " is short, and says it without a controller too")
            local ok, at = pcall(tip.at)
            check(ok and type(at) == "table" and at.SetPoint ~= nil, "tips: " .. tip.id .. " points at something")
            check(not tip.when or pcall(tip.when), "tips: " .. tip.id .. " can say if it's time")
        end
    end

    -- One at a time, on the page that is open.
    local page = "buy"
    H.tab = page
    local list, whens = H.tipPages[page], {}
    for index, tip in ipairs(list) do whens[index] = tip.when; tip.when = nil end
    local count = 0
    for _, tip in ipairs(list) do if not tip.padOnly then count = count + 1 end end
    H.tipsButton.__scripts.OnClick(H.tipsButton)
    check(tips.now == list[1] and tips.band.__shown and height > bare, "tips: the Tips button brings the page's, and the window grows for it")
    check(tips.band.text.__text:find("Tip 1 of " .. count, 1, true) and not tips.band.text.__text:find("{", 1, true), "tips: it says which of how many")
    local steps = 0
    while tips.now and steps < 9 do
        local was = tips.now
        tips.band.got.__scripts.OnClick(tips.band.got)
        steps = steps + 1
        check(tips.now ~= was and ns.db.firstTips.seen[was.id], "tips: Got it, and it doesn't come back")
    end
    check(steps == count and not tips.band.__shown and not tips.mark.__shown and height == bare, "tips: after the last the window is as it was")

    -- With a controller X is Got it, unless the cursor is elsewhere.
    hints.PadUI = function() return true end
    hints.Current = function() return frame, true end
    ns.db.firstTips = { on = true, seen = {} }
    H.Layout()
    check(tips.now == list[1] and hints.DetailsWord(frame) == "Got it", "tips: with a controller X says Got it")
    hints.Details()
    check(ns.db.firstTips.seen[list[1].id] and tips.now ~= list[1], "tips: and X does it")
    ns.db.firstTips = { on = true, seen = {} }
    H.Layout()
    hints.Current = function() return UIParent, false end
    check(hints.DetailsWord(frame) ~= "Got it", "tips: X is left alone with the cursor in another window")
    hints.Current = function() return frame, true end
    -- Not in a fight.
    local fight = InCombatLockdown
    InCombatLockdown = function() return true end
    local was, before = tips.now, height
    ns.db.firstTips.seen[list[1].id] = true
    hints.TickTip(frame)
    check(tips.now == was and height == before and hints.DetailsWord(frame) ~= "Got it", "tips: nothing changes in a fight")
    InCombatLockdown = fight
    ns.db.firstTips.seen = {}
    H.Layout()
    -- The button again, with one up: no more of them.
    H.tipsButton.__scripts.OnClick(H.tipsButton)
    check(ns.db.firstTips.on == false and not tips.now and not tips.band.__shown, "tips: the button stops them")
    -- What it's about isn't on screen yet: it waits.
    ns.db.firstTips = { on = true, seen = {} }
    local ready = false
    list[1].when = function() return ready end
    H.Layout()
    check(not tips.now, "tips: one waits until what it's about is there")
    ready = true
    hints.TickTip(frame)
    check(tips.now == list[1], "tips: and then it comes")

    for index, tip in ipairs(list) do tip.when = whens[index] end
    ns.db.firstTips, tips.again = { on = false, seen = {} }, nil
    hints.PadUI, hints.Current, frame.IsVisible, frame.SetSize, H.tab = pad, current, shown, realSize, tab
    H.Layout()
end

-- The strip along the bottom of the real window: the controller in use and
-- no room beside it. The window grows, the pages keep their height.
do
    local H = ns.H
    local hints, frame = ns.PadHints, H.Frame()
    local pad, realHeight, heights, bottoms = hints.PadUI, frame.SetSize, {}, {}
    local width, shown = UIParent.GetWidth, frame.IsVisible
    UIParent.GetWidth = function() return 1000 end
    hints.PadUI = function() return true end
    frame.IsVisible = function() return true end
    frame.GetRect = function() return 40, 0, 900, 600 end
    frame.SetSize = function(_, _, h) heights[#heights + 1] = h end
    H.Layout()
    check(#heights == 2 and heights[2] > heights[1] and H.stripHeight == heights[2] - heights[1], "strip: the window grows by just the strip")
    check(frame.padStrip.on and frame.padStrip.__shown, "strip: and it shows")
    local row = CreateFrame("Button", nil, frame)
    row.GetParent = function() return frame end
    row.IsVisible = function() return true end
    local owners, realOwner = 0, GameTooltip.SetOwner
    GameTooltip.SetOwner = function() owners = owners + 1 end
    H.Tip(row, function(tip) tip:SetText("Name"); tip:AddLine("What it does.") end)
    check(owners == 0 and (frame.padStrip.columns[1].__text or ""):find("What it does.", 1, true), "strip: a tooltip of this window is written there, not opened")
    do
        local you, usable, info = ns.ForYouLines, ns.UsableByLinesKept, C_TooltipInfo
        ns.ForYouLines = function() return { { "For you: Better", 0.4, 1, 0.4 } } end
        ns.UsableByLinesKept = function() return nil end
        C_TooltipInfo = { GetItemByID = function(id) return { id = id, lines = { { leftText = "Hat" } } } end }
        H.Tip(row, function(tip) tip:SetItemByID(5) end)
        local said = ""
        for _, column in ipairs(frame.padStrip.columns) do said = said .. (column.__text or "") end
        check(said:find("Hat", 1, true) and said:find("For you: Better", 1, true), "strip: an item says better or worse for you too")
        ns.ForYouLines, ns.UsableByLinesKept, C_TooltipInfo = you, usable, info
    end
    hints.PadUI, heights = function() return false end, {}
    H.Layout()
    check(#heights == 1 and H.stripHeight == 0 and not frame.padStrip.__shown, "strip: without the controller the window is as it was")
    hints.PadUI, UIParent.GetWidth, frame.IsVisible, frame.SetSize, frame.GetRect, GameTooltip.SetOwner = pad, width, shown, realHeight, nil, realOwner
end

-- What the other addons ask before adding their lines to this window's tooltip.
do
    local H = ns.H
    local own, clear, you, current = H.OwnTip, H.KeepClear, ns.ForYouLines, H.Current
    local tab, mine, stays = "buy", true, false
    H.OwnTip, H.KeepClear, H.Current = function() return mine end, function() return stays end, function() return tab end
    ns.ForYouLines = function(id) return id == 5 and { { "For you" } } or nil end
    check(AuctionMate_SaysForYou(GameTooltip, "|Hitem:5::|h[Hat]|h") and not AuctionMate_SaysForYou(GameTooltip, "|Hitem:6::|h[Rock]|h") and not AuctionMate_SaysForYou(GameTooltip, nil),
        "asked: it says For you itself, for gear")
    stays = true
    check(not AuctionMate_SaysForYou(GameTooltip, "item:5"), "asked: not when the game's own comparison is shown instead")
    check(AuctionMate_Buying(GameTooltip) == true, "asked: buying on the Buy tab")
    tab = "sell"
    check(not AuctionMate_Buying(GameTooltip), "asked: not on the Sell tab")
    tab, mine = "buy", false
    check(not AuctionMate_Buying(GameTooltip) and not AuctionMate_SaysForYou(GameTooltip, "item:5"), "asked: other tooltips (bags, chat) are left alone")
    H.OwnTip, H.KeepClear, ns.ForYouLines, H.Current = own, clear, you, current
    -- More than five others: every one is compared for the short line.
    local facts, chars, compare, info = ns.MyCharacters, nil, ns.GearCompare, C_Item.GetItemInfo
    C_Item.GetItemInfo = function() return "Shoes", "link", 1, 5, 5, "Armor", "Cloth", 1, "INVTYPE_FEET", 0, 0, 4, 1 end
    ns.MyCharacters = function()
        local list = { { name = "Me", classFile = "MAGE", level = 10, me = true, gear = {} } }
        for n = 1, 7 do list[#list + 1] = { name = "Alt" .. n, classFile = "MAGE", level = 10, gear = { n = n } } end
        return list
    end
    ns.GearCompare = function(_, _, gear) return { verdict = gear.n == 7 and "better" or "worse", stats = {}, small = 0 } end
    local short = ns.ShortUsable(ns.UsableByLines(5, "item:5"))
    check(#short == 1 and short[1][1] == "Better for: Alt7", "tips: the seventh character counts too: " .. tostring(short[1] and short[1][1]))
    -- Somebody's worn gear still loading: not "no better", and asked again.
    local ready = false
    ns.GearCompare = function(_, _, gear)
        if gear.n == 7 and not ready then return nil end
        return { verdict = gear.n == 7 and "better" or "worse", stats = {}, small = 0 }
    end
    ns.ForgetBetter()
    local words = ns.ShortUsable(ns.UsableByLinesKept(5, "item:5"))[1][1]
    check(words == "Checking your other characters...", "tips: gear still loading: says it's checking: " .. words)
    local again
    local tip = setmetatable({ Again = function() again = true end }, { __index = function() return function() end end })
    ns.StripLines(tip, 5, "item:5")
    check(again, "tips: and the strip reads it again")
    ready = true
    words = ns.ShortUsable(ns.UsableByLinesKept(5, "item:5"))[1][1]
    check(words == "Better for: Alt7", "tips: loaded: the real answer, not a kept one: " .. words)
    ns.ForgetBetter()
    ns.MyCharacters, ns.GearCompare, C_Item.GetItemInfo = facts, compare, info
end

-- 1.16.0: each random ending has its own price.
do
    local MAGIC = "|cnIQ2:|Hitem:3193::::::::20:1491:::1:12918::::::|h[Oak Mallet of Magic]|h|r"
    local MAGIC2 = "|cnIQ2:|Hitem:3193::::::::10:1490::1:1:12918:1:28:5250:::::|h[Oak Mallet of Magic]|h|r"
    local BEAR = "|cnIQ2:|Hitem:3193::::::::10:1490:::1:12722::::::|h[Oak Mallet of the Bear]|h|r"
    check(ns.VersionKey(3193, MAGIC) == "3193:12918" and ns.VersionKey(3193, MAGIC2) == "3193:12918" and ns.VersionKey(3193, BEAR) == "3193:12722",
        "endings: told apart by the link's bonus number, whoever looks and wherever it dropped")
    check(ns.VersionKey(3193, "|Hitem:3193::::::::20:1491:::::::::|h[Oak Mallet]|h") == nil and ns.VersionKey(1, MAGIC) == nil
        and ns.VersionKey(3193, nil) == nil and ns.VersionKey(5, "|Hitem:5::::::::20:1491:::1:3524::::::|h[Sageblade]|h") == nil,
        "endings: none on plain things or named gear")
    local api, junk, H = C_AuctionHouse, JunkMateDB, ns.H
    JunkMateDB = nil
    ns.NotePrice(3193, 2080)
    check(ns.UsualPrice(3193, MAGIC) == nil and ns.OtherVersions(3193, MAGIC) == 2080 and ns.UsualPrice(3193) == 2080, "endings: another's price isn't this one's")
    check(ns.PriceWorry(3193, 500, MAGIC) == nil or not ns.PriceWorry(3193, 500, MAGIC):find("usual", 1, true), "endings: no warning from another's price")
    C_AuctionHouse = setmetatable({ GetNumCommoditySearchResults = function() return 0 end, GetNumItemSearchResults = function() return 2 end,
        GetItemSearchResultInfo = function(_, i) return i == 1 and { itemLink = BEAR, buyoutAmount = 4078 } or { itemLink = MAGIC, buyoutAmount = 6000 } end }, { __index = api })
    local lowest, own, others = ns.ReadLowest(3193, { itemID = 3193 }, MAGIC)
    check(lowest == 6000 and own == false and others == 4078, "endings: the lowest is of the same ending")
    lowest, own, others = ns.ReadLowest(3193, { itemID = 3193 }, "|Hitem:3193::::::::10:1490:::1:12726::::::|h[Oak Mallet of the Wolf]|h")
    check(lowest == nil and others == 4078, "endings: none like it, and what the others cost")
    check(ns.ReadLowest(3193, { itemID = 3193 }) == 4078, "endings: without a link, the lowest of all, as before")
    ns.NoteVersions(3193, { { price = 4078, link = BEAR, mine = 0 }, { price = 6000, link = MAGIC, mine = 0 }, { price = 10, link = MAGIC, mine = 1 }, { link = MAGIC, mine = 0 } })
    check(ns.UsualPrice(3193, MAGIC) == 6000 and ns.UsualPrice(3193, BEAR) == 4078 and ns.OtherVersions(3193, MAGIC) == nil, "endings: a look notes each, yours and bids left out")
    local history = ns.db.history[ns.RealmKey()]
    local today = math.floor(time() / 86400)
    history["3193:12918"] = { { today - 1, 5000 }, { today, 5000 } }
    check(ns.AgainstUsual(3193, 4000, { itemID = 3193, itemSuffix = 7 }, MAGIC) == "20% under", "endings: compared with its own usual price")
    check(ns.AgainstUsual(3193, 4000, { itemID = 3193, itemSuffix = 7 }) == nil, "endings: still not without a link")

    check(ns.db.history[ns.RealmKey()][3193][1][2] == 2080, "endings: a look at some endings isn't noted as the lowest of all")
    JunkMateDB = { auction = { [ns.RealmKey()] = { prices = { [3193] = 1400 }, seen = { [3193] = time() } } } }
    history[3193] = { { today - 1, 720 }, { today, 612 } }
    local WOLF = "|Hitem:3193::::::::10:1490:::1:12726::::::|h[Oak Mallet of the Wolf]|h"
    check(ns.OtherVersions(3193, WOLF) == 1400, "endings: the others' price is the newest read, not a listing gone since")
    JunkMateDB.auction[ns.RealmKey()].seen[3193] = time() - 3 * 86400
    check(ns.OtherVersions(3193, WOLF) == 612, "endings: or the newest search, when that is newer")
    JunkMateDB, history[3193] = nil, { { today, 2080 } }

    -- The Sell tab.
    local kept = { C_Container, C_Item.DoesItemExist, C_AuctionHouse, C_Item.GetItemInfo }
    local suffix = "|cnIQ2:|Hitem:3193::::::::10:1490:::1:12726::::::|h[Oak Mallet of the Wolf]|h|r"
    C_Container = { GetContainerNumSlots = function(i) return i == 0 and 1 or 0 end,
        GetContainerItemInfo = function(b, s) return b == 0 and s == 1 and { itemID = 3193, stackCount = 1, iconFileID = 1, quality = 2, hyperlink = suffix } or nil end }
    C_Item.DoesItemExist = function(location) return location.slot == 1 end
    C_AuctionHouse.GetItemCommodityStatus = function() return 1 end
    C_AuctionHouse.GetItemKeyFromItem = function() return { itemID = 3193, itemLevel = 0, itemSuffix = 0 } end
    C_AuctionHouse.CalculateItemDeposit = function() return 5 end
    C_AuctionHouse.SendSearchQuery = function() end
    AuctionMateHouse:Show()
    local refresh, target = H.PadRefresh, nil
    H.PadRefresh = function(button) target = button or target end
    H.SellLocation(ItemLocation:CreateFromBagAndSlot(0, 1))
    H.PadRefresh = refresh
    check(target and rawget(target, "label") and target.label.__text == "Like others", "endings: the controller's cursor starts on Like others, not on a grayed-out Post")
    check(ns.Sellable()[1].usual == nil and ns.Sellable()[1].other == 2080, "endings: the bag list knows it's the others' price")
    Fire("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 3193, itemLevel = 0, itemSuffix = 0 })
    local facts, likeOthers, marked, post
    for _, f in ipairs(Frames()) do
        local text, label = rawget(f, "__text"), rawget(f, "label")
        if type(text) == "string" then
            if text:find("None like this for sale, other versions from", 1, true) then facts = f end
            if text:find("other version|r", 1, true) then marked = f end
            if text == "Give it a price, or press Like others." then post = f end
        end
        if label and label.__text == "Like others" then likeOthers = f end
    end
    check(facts and marked and post, "endings: none like it for sale is said, the others are marked, and no price is filled in from them")
    check(likeOthers and likeOthers.allowed ~= false, "endings: one press takes the others' price instead")
    likeOthers.__scripts.OnClick(likeOthers)
    local sums
    for _, f in ipairs(Frames()) do local text = rawget(f, "__text"); if type(text) == "string" and text:find("^You get") then sums = text end end
    check(sums and sums:find(ns.MoneyText(4078 * 0.95), 1, true), "endings: and that is what it is priced at: " .. tostring(sums))
    C_Container, C_Item.DoesItemExist, C_AuctionHouse, C_Item.GetItemInfo = unpack(kept, 1, 4)
    C_AuctionHouse, JunkMateDB = api, junk
end

-- What a controller can't do is said, with what to do instead.
do
    local was = ns.PadHints.PadUI
    local function Pad(on) ns.PadHints.PadUI = function() return on end end
    Pad(true); ns.ShowErrorCopy()
    local copy, focus = _G.AuctionMateErrorCopy, 0
    copy.box.SetFocus = function() focus = focus + 1 end
    ns.ShowErrorCopy()
    check(copy.how:GetText():find("takes a keyboard", 1, true) and copy.how:GetText():find("screenshot", 1, true) and focus == 0,
        "controller: the bug report page says copying takes a keyboard, and doesn't open one over itself")
    Pad(false); ns.ShowErrorCopy()
    check(copy.how:GetText():find("Press Ctrl+C", 1, true) and focus == 1, "mouse: the bug report page as before")
    copy:Hide()
    ns.PadHints.PadUI = was
end

-- A price last seen over 30 days ago is not given to other addons.
do
    local usual = ns.UsualPrice
    ns.UsualPrice = function() return 50, "AuctionMate", 1, time() - 40 * 86400 end
    check(AuctionMate_PriceOf(2589) == nil, "price for others: not one 40 days old")
    ns.UsualPrice = function() return 50, "AuctionMate", 1, time() - 5 * 86400 end
    check(AuctionMate_PriceOf(2589) == 50, "price for others: one 5 days old is fine")
    ns.UsualPrice = usual
end
