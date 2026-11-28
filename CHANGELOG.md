# AuctionMate

## 0.2.0

- **New: cost and profit beside the profession window.** Pick a recipe and a panel shows what each reagent costs at the auction house, the whole craft's cost, what the result sells for there after the 5% cut, and the profit or loss. Reagents without a price yet are named, and no profit is guessed until every price is known. Works with the modern profession window and the older one.
- **More prices to work with:** every search you make at the auction house is remembered (the lowest price of each result). Without JunkMate installed, AuctionMate also reads the whole auction house when it opens (the game allows that once every 15 minutes); with JunkMate, JunkMate does that read and AuctionMate uses its prices.
- New settings and commands: `/auctionmate craft` (the panel on or off), `/auctionmate scan` (read the open auction house now).

## 0.1.1

- First release on CurseForge. No changes to how the addon works.

## 0.1.0

- First release: on the auction house's Sell tab, prices what you put up just under the lowest listing (1 copper, 5% or the same; never under your own listing), once per item so your own price is left alone; a line above Post shows the lowest listing and the usual price (the middle of the last 14 days' lowest, or JunkMate's price), in red when the price is under half the usual or below what a vendor pays; settings in Options > AddOns and `/auctionmate`; does nothing when Auctionator is installed.
