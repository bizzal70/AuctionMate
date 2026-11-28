# AuctionMate

## 0.3.0

- **New: shopping lists.** Keep named lists of things to buy, each with how many you want. The lists show how many you already have in your bags, what's still to buy and roughly what it will cost. At the auction house, **Search** on an item runs the game's own search for it, and **Search next** steps through what's still needed; you buy in the game's Buy tab as usual (AuctionMate never buys anything itself).
- **From the crafting panel:** "Add the reagents to a shopping list" puts one craft's reagents on your list (press again for another craft's worth).
- Add items by typing a name or shift-clicking an item into the box; **Delete list** asks you to press twice. The lists open with the auction house, and anywhere with `/auctionmate lists` or the button in Esc > Options > AddOns > AuctionMate.

## 0.2.0

- **New: cost and profit beside the profession window.** Pick a recipe and a panel shows what each reagent costs at the auction house, the whole craft's cost, what the result sells for there after the 5% cut, and the profit or loss. Reagents without a price yet are named, and no profit is guessed until every price is known. Works with the modern profession window and the older one.
- **More prices to work with:** every search you make at the auction house is remembered (the lowest price of each result). Without JunkMate installed, AuctionMate also reads the whole auction house when it opens (the game allows that once every 15 minutes); with JunkMate, JunkMate does that read and AuctionMate uses its prices.
- New settings and commands: `/auctionmate craft` (the panel on or off), `/auctionmate scan` (read the open auction house now).

## 0.1.1

- First release on CurseForge. No changes to how the addon works.

## 0.1.0

- First release: on the auction house's Sell tab, prices what you put up just under the lowest listing (1 copper, 5% or the same; never under your own listing), once per item so your own price is left alone; a line above Post shows the lowest listing and the usual price (the middle of the last 14 days' lowest, or JunkMate's price), in red when the price is under half the usual or below what a vendor pays; settings in Options > AddOns and `/auctionmate`; does nothing when Auctionator is installed.
