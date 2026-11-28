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
- `Options.lua`: Settings canvas "AuctionMate" with three rows; `/auctionmate` opens it (`Settings.OpenToCategory`).
- **Not yet seen in game:** all of it. The sell frame field names (`PriceInput`, `PostButton`, `GetItem`) are Retail's Blizzard_AuctionHouseUI; the user says Forever's AH looks modern (Buy/Sell/Auctions tabs).
