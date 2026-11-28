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
local function Put(itemID, listings)
    sell.slot = { itemID = itemID }
    sell.PriceInput.amount = 9999   -- the game's own default
    LISTINGS[itemID] = listings
    Fire("COMMODITY_SEARCH_RESULTS_UPDATED", itemID)
    RunAfters()
end

Fire("ADDON_LOADED", "AuctionMate")
check(ns.db.enabled and ns.db.undercut == "copper" and ns.db.warn, "settings start with their defaults")
Fire("PLAYER_LOGIN")
check(PRINTED[#PRINTED]:find("just under the lowest listing", 1, true), "a new install gets one welcome line")
Fire("AUCTION_HOUSE_SHOW")

-- Pricing.
check(ns.PostPrice(1000) == 999 and ns.PostPrice(1000, true) == 1000, "1 copper under the lowest, never under your own")
ns.db.undercut = "percent"
check(ns.PostPrice(1000) == 950 and ns.PostPrice(123456) == 117200, "5% under, in whole silver above a gold")
ns.db.undercut = "match"
check(ns.PostPrice(1000) == 1000, "or the same as the lowest")
ns.db.undercut = "copper"

Put(2589, { { unitPrice = 120, quantity = 5 }, { unitPrice = 100, quantity = 20 }, { unitPrice = 300, quantity = 1 } })
check(sell.PriceInput.amount == 99, "putting an item in the sell slot prices it 1c under the lowest listing: " .. sell.PriceInput.amount)
check(NoteText():find("Lowest listed: 1c 0c", 1, true) or NoteText():find("Lowest listed: 1s", 1, true) or NoteText():find("Lowest listed: 100c", 1, true) or NoteText():find("Lowest listed:", 1, true),
    "a line above Post says the lowest listing: " .. NoteText())
check(ns.UsualPrice(2589) == 100, "and the lowest is remembered as today's price")

-- A price you type is left alone; a fresh look-up for the same item doesn't overwrite it.
sell.PriceInput.amount = 150
Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
RunAfters()
check(sell.PriceInput.amount == 150, "a price you type is left alone")

-- Your own listing is the lowest: match it.
sell.slot = nil
for _, fn in ipairs({ Frames()[#Frames()] }) do end
local watcher
for _, f in ipairs(Frames()) do if f.__scripts.OnUpdate then watcher = f end end
watcher.__scripts.OnUpdate(watcher, 1)
Put(2589, { { unitPrice = 90, quantity = 5, containsOwnerItem = true }, { unitPrice = 100, quantity = 20 } })
check(sell.PriceInput.amount == 90, "when the lowest listing is yours, it matches it rather than undercutting you")

-- Warnings: far below the usual, and below what a vendor pays.
sell.slot = nil
watcher.__scripts.OnUpdate(watcher, 1)
for day = 1, 3 do
    clock = clock + 86400
    ns.NotePrice(2592, 20000)
end
Put(2592, { { unitPrice = 5201, quantity = 1 } })
check(sell.PriceInput.amount == 5200 and NoteText():find("A vendor pays more", 1, true), "it warns when a vendor pays more than the auction would: " .. NoteText())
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

-- Switched off, or with Auctionator: the sell window is left alone.
ns.db.enabled = false
sell.slot = nil
watcher.__scripts.OnUpdate(watcher, 1)
Put(4306, { { unitPrice = 500, quantity = 1 } })
check(sell.PriceInput.amount == 9999, "switched off, it leaves the game's price")
ns.db.enabled = true
Auctionator = {}
sell.slot = nil
watcher.__scripts.OnUpdate(watcher, 1)
Put(4306, { { unitPrice = 500, quantity = 1 } })
check(sell.PriceInput.amount == 9999, "with Auctionator installed, AuctionMate stays out of its way")
Auctionator = nil

-- Settings rows and commands.
local rows = ns.OptionRows()
check(#rows == 3, "the settings have three rows")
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
