# AuctionMate

Auction house helper for WoW Forever (1.60.x, Retail API). One addon, one repository: `bizzal70/AuctionMate`. Built 2026-11-28 at the user's request as the home for Auctionator-style features when Auctionator isn't installed (user chose a separate addon over growing JunkMate, and the name). Planned next, in the user's words "the same features" as Auctionator: crafting cost and profit, shopping lists, undercut check and cancel.

## Workflow

- **No local `.git`.** GitHub holds all history; work in a throwaway clone.
- `python tests/run.py` runs `tests/test_auctionmate.lua` in real Lua 5.1 (`lupa`) against `tests/wow_stub.lua` (copied from RangeShade). It proves the addon's own logic only.
- A tag starting with `v` runs `.github/workflows/release.yml` (BigWigs packager). CurseForge upload needs `## X-Curse-Project-ID` in the TOC and the `CF_API_KEY` secret.

## How it works

- `Core.lua`: settings (`enabled`, `undercut` = copper / percent / match, `warn`, `welcomed`), `AuctionMateDB.history["Realm-Faction"][itemID] = { {day, lowest copper each}, ... }` (one per day, 14 days), `ns.UsualPrice` (lower middle of the days, else `JunkMateDB.auction[key].prices[itemID]`), `ns.PostPrice(lowest, own)`. `ns.Active()` is false with Auctionator loaded (`type(Auctionator) == "table"`), so nothing happens then.
- `Sell.lua`: on `COMMODITY_SEARCH_RESULTS_UPDATED(itemID)` / `ITEM_SEARCH_RESULTS_UPDATED(itemKey)`, for `AuctionHouseFrame.CommoditiesSellFrame` / `ItemSellFrame` shown with that item (`frame:GetItem()` -> `C_Item.GetItemID`), reads the lowest via `C_AuctionHouse.GetCommoditySearchResultInfo(itemID, i).unitPrice` or `GetItemSearchResultInfo(itemKey, i).buyoutAmount` (`containsOwnerItem` = yours), notes it, and 0.1 s later (after the game's own default) sets `frame.PriceInput:SetAmount(price)` then `UpdateTotalPrice`/`UpdatePostState` if present, once per item placed. A FontString above `frame.PostButton` refreshed every 0.25 s while the AH is open. Never clicks Post.
- `Prices.lua` (0.2.0): notes `C_AuctionHouse.GetBrowseResults()` minPrice per item on AUCTION_HOUSE_BROWSE_RESULTS_UPDATED/ADDED into the history; full read (`ReplicateItems`, 15 min via `db.lastScan`, `GetReplicateItemInfo(0..n-1)` 3rd/10th/17th values, 500 per frame) on AUCTION_HOUSE_SHOW only when `ns.ScansItself()`: active, `db.scan`, and JunkMate not loaded (`C_AddOns.IsAddOnLoaded("JunkMate")`).
- `Craft.lua` (0.2.0): panel `AuctionMateCraftPanel` beside `ProfessionsFrame`/`TradeSkillFrame` (left of it when no room), refreshed every 0.5 s while open (TRADE_SKILL_SHOW/LIST_UPDATE start, TRADE_SKILL_CLOSE stops). Selected recipe: `ProfessionsFrame.CraftingPage.SchematicForm:GetRecipeInfo().recipeID` or the EventRegistry `ProfessionsRecipeListMixin.Event.OnRecipeSelected` callback, read with `C_TradeSkillUI.GetRecipeSchematic(id, false)` (basic required slots, quantityMin/Max); else classic `GetTradeSkillSelectionIndex` + `GetTradeSkillReagentInfo`/`ItemLink`/`NumMade`. `ns.CraftNumbers`: cost = sum of `UsualPrice` x n; sells = UsualPrice(out) x made x 0.95; profit only with every price known. Same profession API as AltGlance's planner (C_TradeSkillUI.OpenTradeSkill seen working on Forever); the SchematicForm path is unverified.
- `Shopping.lua` (0.3.0): `AuctionMateDB.lists = { { name, items = { { id, name, want } } } }`, `listIndex`, `shoppingShown`, `shoppingPoint`. Panel `AuctionMateShopping` beside AuctionHouseFrame (opens on AUCTION_HOUSE_SHOW unless closed with its x; closes with the AH; `/auctionmate lists` anywhere). Have = `C_Item.GetItemCount(id)` (bags). Search: `AuctionHouseFrame:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)`, `SearchBar.SearchBox:SetText(name)` then `SearchBar:StartSearch()` (or SearchButton:Click, or `C_AuctionHouse.SendBrowseQuery`). Add box takes a typed name or a shift-clicked link (hooksecurefunc ChatEdit_InsertLink while it has focus). Delete list press-twice (4 s). Craft panel button `ns.AddRecipeToList` adds one craft's reagents to the current list or a new "Crafting" list. Unverified in game: the SearchBar calls.
- `Mine.lua` (0.4.0): panel `AuctionMateMine` left of AuctionHouseFrame (opens with the AH unless closed with its x; `/auctionmate check`). `C_AuctionHouse.QueryOwnedAuctions` on open; `GetNumOwnedAuctions`/`GetOwnedAuctionInfo(i)` (itemKey, itemLink, quantity, buyoutAmount taken as per item, status 1 = sold). Check queues one `SendSearchQuery(itemKey, priceSort, true)` per item, the next when COMMODITY_SEARCH_RESULTS_UPDATED / ITEM_SEARCH_RESULTS_UPDATED answers (or after 4 s), respecting `IsThrottledMessageSystemReady`; competition = lowest result without `containsOwnerItem`. Cancel: press twice (4 s), second press calls `C_AuctionHouse.CancelAuction(auctionID)` inside the click (hardware event), showing `GetCancelCost`. Unverified in game: whether buyoutAmount is per item for commodities, and the owned-auction calls.
- `Dock.lua` (0.5.0): Shopping (`AuctionMateShopping`) and Your auctions (`AuctionMateMine`) are two panels of one docked window: same size (`ns.DOCK_HEIGHT` 350, width 330), same place (`db.dockPoint`, else right of AuctionHouseFrame, left when no room), header tabs (`ns.AddTabs`), `ns.ShowAuctionTab(key)` shows one and hides the other (`db.amTab`), the x calls `ns.CloseAuctionWindow()` (`db.amShown = false`, so the AH doesn't reopen it). Shared look in Core.lua: `ns.Fill`, `ns.Outline`, `ns.Button`, `ns.StyleWindow` (body, gold outline, brown header band with title and x, header drag). Full reads (Prices.lua) keep one latest price per item in `db.latest[realmKey][itemID]` (used by `ns.UsualPrice` after the history), read once per scan (`reading` flag) with a 6 ms per-frame budget and no per-listing closures.
- `Options.lua`: Settings canvas "AuctionMate" with three rows; `/auctionmate` opens it (`Settings.OpenToCategory`).
- **Not yet seen in game:** all of it. The sell frame field names (`PriceInput`, `PostButton`, `GetItem`) are Retail's Blizzard_AuctionHouseUI; the user says Forever's AH looks modern (Buy/Sell/Auctions tabs).

## The window (1.0, branch v1-window)

`House.lua` is the shell (frame, tabs, widgets, sizes, controller, swapping
with the game's window), `HouseBuy/HouseSell/HouseMine.lua` the tabs. The
game's window must stay shown (hiding it ends the visit), so it is scaled to
nothing; never call its methods (taint). Post, buy, bid and cancel only inside
a press. `/auctionmate debug` prints `H.Info()` and blocked calls. A `v*` tag
uploads to CurseForge: test builds get no tag.

`Debug.lua` is the test builds' recorder (`db.debugLog`): it wraps and hooks
from outside, nothing calls it. For a public release put `#` before it in the
TOC; `tests/run.py` fails a version without "test" in it that still lists it.
