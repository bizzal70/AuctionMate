# AuctionMate

## 1.0.0-test19

- The window is the size of the game's own windows; "Size: large" is there for touch.
- Test builds: where the time goes when the window opens.

## 1.0.0-test18

- My auctions says "Loading your auctions..." until the game has answered, rather than that you have nothing up.
- Search results whose names are still on their way say "Loading...".

## 1.0.0-test17

- Test builds: a picture of every screen and every press.

## 1.0.0-test16

- JunkMate's panel and the bags are put away before they are drawn, so nothing flashes up.
- A look-up the game ignored is asked again at once, instead of after 4 seconds: the first thing you choose to sell shows its prices sooner.
- Sell: things the game was still loading are no longer missing from the list until the bags change.
- After the last of something is put up, the controller goes to the top of the bags list.
- A new search clears the count of the one before.

## 1.0.0-test15

- The bags close when AuctionMate's window opens, as the Sell tab lists what is in them. They can still be opened by hand, and a setting (Options > AddOns > AuctionMate) keeps them open.

## 1.0.0-test14

- Check for undercuts: an item the game hasn't loaded yet is waited for, and one that gets no answer is asked again, so one press is enough.
- My auctions: names come from the auction house itself and appear as they load, instead of "item 4240".
- Buy: the whole "How many" heading shows.
- Passing quickly over the My auctions tab no longer asks the game for anything.

## 1.0.0-test13

- Selling gear: looks up what others ask the way that works on Forever. Test 12 said "Nobody else is selling this" when others were; it now only says so when the game says so.
- My auctions: names that weren't loaded yet no longer stay blank.

## 1.0.0-test12

- Selling something nobody else has up: it says so at once, instead of "The auction house isn't answering".
- Sell: "How many, of 3" no longer runs under the buttons. My auctions: the whole heading shows.
- Controller: the cursor no longer stops on headings.

## 1.0.0-test11

- Buying gear: Buy says Buying... until the game answers, and says so if the game didn't send it, so nothing is asked for twice.
- Two days of prices that don't agree no longer count as usual; the newer is shown as last seen.
- Going back to the start shows the top of the kinds list, folded up.

## 1.0.0-test10

- Item tips open beside the window instead of over its buttons and prices.
- Controller: Up from an item's first listing goes to Back, choosing a listing goes to Buy, and Back returns to the line it was opened from. Coming back to Buy starts in the results.
- Gear listings: the column with the time left says so.

## 1.0.0-test9

- Choosing kinds quickly showed the wrong list: the auction house drops a search sent too soon after the last, and the older answer showed under the newer name. The latest search now waits its turn, and one that gets no answer is asked again. So is an opened item.
- Sell: the price column says Usual, which is what it is, and updates when the price is looked up.
- Shopping lists: the controller starts on Add when the list is empty.
- The recorder tells the mouse from the controller.

## 1.0.0-test8

- Controller: the cursor starts in the list on opening, and Down from the top buttons and from Check for undercuts reaches the list. Before, the game's cursor found nothing there and stayed on the top row.
- What a search found no longer stays at the bottom of the other tabs.
- Sell: more room for item names.
- The recorder skips windows that are underneath this one.

## 1.0.0-test7

- The recorder notes everything by itself: every call with what went in and came out, what the window says, taps and slides and what was under them, the controller cursor, typing, what the auction house answered, stutters, other windows in the way, and a screenshot of each screen once per version and device.

## 1.0.0-test6

- Test builds remind you to save the notes: a "Reload now" banner on leaving the auctioneer with a bug marked or plenty noted, and every ten minutes while there is something to save. The window's own Save button turns gold.

## 1.0.0-test5

- The recorder keeps a running state: what has been used, on which screen, by controller or mouse, and whether it worked.

## 1.0.0-test4

- Test builds record what the window does (Debug.lua, left out of public releases). **Bug** in the header, or `/auctionmate bug what's wrong`, marks the moment with a screenshot; `/auctionmate log` says how many notes there are. No other players' names are kept.

## 1.0.0-test3

- An open item on Buy has **Add to shopping list**.
- "Against usual" leaves out items with endings ("of the Falcon"): every ending shares one price, so it read "567% over".
- Sell asks again when the game drops a price look-up, and says "Last price" or "Last seen" when only one price backs it up.
- My auctions says "none undercut" after a check finds none. The window is solid, so names behind it don't show through.

## 1.0.0-test2

- **Buy opens on a starting list:** what's still to buy on your shopping lists, and what you looked at lately. Back (or B) returns to it from a search.
- **The bar at the right of every list can be grabbed** and slid with a finger or the mouse, or pressed to jump; it is wide enough for a thumb.
- **Filters**, as the game has them: only what you can use, quality, and a level range, with "Around my level". They are remembered, and the button says how many are on.
- "Against usual" only shows when several days of prices back it up.
- Larger column headings and hints; opening up a kind of thing leaves the controller there; the window starts higher with a controller, clear of the action buttons.

## 1.0.0-test1

A test version, not on CurseForge.

- **AuctionMate's own auction house window,** in place of the game's and of the panels beside it: Buy, Sell, My auctions and Shopping lists, one tab each.
- **For a controller, a touchscreen, or a keyboard and mouse.** Rows and buttons are large with a controller and small without (or pick with the Size button); lists scroll by wheel, finger or stick.
- **The price is filled in again** on the Sell tab: it's AuctionMate's own box, so nothing of the game's is touched.
- "Game's window" swaps to the game's for a visit; `/auctionmate window` turns AuctionMate's off.

## 0.11.0

- **Suggests the price instead of typing it in.** AuctionMate typing your price into the game's own sell window made the game block its windows afterwards ("AuctionMate has been blocked from an action only available to the Blizzard UI", seen at the profession window). Now it says the price in large letters under the Post button ("Price it at 9s 74c", 1 copper under the lowest listing) and you type it; the line turns green when you have.
- **The price note sits under the Post button,** clear of the game's Deposit and Total Price lines (it was printed on top of them).
- **The Shopping lists and Your auctions window is wider,** its tabs as wide as their names, and its buttons as wide as their words: on a handheld's larger text the tabs ran together and "Search next" ran off the edge.

## 0.10.3

- **Clearer crafting buttons:** "Buy these: add to shopping list" and "Get these from my alts: plan it here", each explained when you hover it. The one that helps most lights up: green on "Get these from my alts" when your other characters hold enough to make more than you can alone, gold on "Buy these" when nobody has the reagents.

## 0.10.2

- The crafting panel is wider, so full character names fit on a handheld's larger text ("Bizzshan Wolfsbane (you)", not "(y..."). "Plan this craft here" fits on its button (it spilled out of the panel); hover it for what it does. The total reads "All together (mailed to one)".

## 0.10.1

- The crafting panel sits clear of the profession window's tabs (it covered the top one on Forever's window), with roomier lines and buttons, easier to read and tap on a handheld.

## 0.10.0

- **Plan this craft here:** with AltGlance, a button on the crafting panel plans one craft of the selected recipe (a press each) with this character as the crafter, so your other characters are reminded what to send here when you log in to them.
- AltGlance's craft plan card can put what nobody has yet on a "Craft plan" shopping list.

## 0.9.0

- **Who can make it:** the cost-and-profit panel beside the profession window now lists your characters holding the recipe's reagents (bags, bank and mail waiting for them), how many times each can make it, what each holds of each reagent ("Stringy Wolf Meat 3/1"), and how many you could make with everything mailed to one character. Your other characters come from AltGlance (only those on this character's realm and faction); without AltGlance it shows you alone.

## 0.8.1

- **Every failure goes in the error log:** when a part of AuctionMate runs into trouble and carries on (the ones it used to catch quietly), that's now noted in the error log too, with which part it was, as well as Lua errors. `/auctionmate errors` shows them; with your saved data shared, they can be read from either device.

## 0.8.0

- **Found a bug? Copy it:** when AuctionMate hits a Lua error it now notes it (the last 25, repeats counted rather than repeated) and says so in chat once. `/auctionmate errors` lists them, `/auctionmate errors copy` opens them ready to copy into a comment on CurseForge or an issue on GitHub, and `/auctionmate errors clear` empties the log. The game's own error handling is unchanged.

## 0.7.1

- **One realm name in all three addons:** when Forever gives an empty realm name and nothing else remembers it, the name is taken from AltGlance the way AltGlance itself does: the one most of that server's characters have, so a stray name saved by an old AltGlance can't split your prices into a second list.

## 0.7.0

- **Typed names work fully:** an item added to a shopping list by typing its name now finds the item, so the list counts what's in your bags and shows its price (before, it stayed "0 of N, no price" for good). If the game doesn't know the name yet, hovering says to shift-click it instead.
- **Prices say how much they rest on:** "usual (over 5 days) 7g" when several days back it up, "last seen 7g" when there's only one price. A JunkMate read days newer than anything you searched for is used instead of an old search, and JunkMate prices older than 30 days aren't used (JunkMate doesn't act on them either).
- **"Lowest listed" is from today:** when nothing is listed any more the sell line says "None listed right now", instead of an earlier visit's price.
- **Your auctions never gives a false all-clear:** auctions that weren't checked are counted ("2 not checked yet: press Check") instead of "None of your auctions is undercut", and pressing Check before the game has sent your auctions checks them as soon as they arrive.
- **`/auctionmate scan` reads now** (through JunkMate when it's installed), like clicking the price status; `/auctionmate scan auto` switches the automatic read on or off.
- **Clearer on and off:** the main setting says it switches all of AuctionMate (pricing, shopping lists, your auctions, crafting costs), not just pricing.

## 0.6.1

- **Prices stay together when Forever forgets the realm's name:** on the odd login where the game gives an empty realm name, AuctionMate now uses the name last seen for that server (the same rule as JunkMate and AltGlance), instead of starting a second, empty price list, and still finds JunkMate's prices.

## 0.6.0

- **Clearer price status:** the header says "Reading prices 40%" (yellow) while a read is going, "Prices up to date" (green) after one, or how old they are. Hover it for the whole story: when the last read was and how many items, when the next one comes, and that searching updates a price straight away. Click it to read now when the game allows.
- **Prices stay fresh while you shop:** with the auction house left open, it's read again by itself as soon as the game allows (every 15 minutes), quietly. With JunkMate installed, JunkMate 0.23.5 does this.
- **Shopping lists explain themselves:** with no lists (or an empty one) the window says what to do in three steps; the boxes say what goes in them; the list arrows and Delete list only show when there's something to step through or delete; columns have headings; hovering an item shows what you have, its usual price and what a click does.

## 0.5.1

- **See when prices are read:** the window's header says how the auction house read is going ("Reading prices... 40%"), then "Prices read 2 min ago". With JunkMate installed it shows JunkMate's read (JunkMate 0.23.4 or later).
- The window is a little wider, its columns line up with their headings, and Check sits at the bottom of Your auctions.

## 0.5.0

- **One window beside the auction house, with two tabs:** Shopping lists and Your auctions now share one place to the right of the game's window (to its left when there's no room), instead of two panels opening at once, one of them over the auction house. It opens on the tab you used last and remembers where you drag it (by its header). Close it with its x and it stays closed at the auction house until you open it again (`/auctionmate lists`, `/auctionmate check`, or the buttons in Esc > Options > AddOns > AuctionMate).
- **The same look as the author's other addons:** a header band with the title, a gold outline, and matching buttons; the crafting panel too.
- **Less lag:** reading the whole auction house happens once per read, wastes nothing per listing, and stops each frame after a few milliseconds. Its prices are kept as one latest price per item, so the saved data stays small; the day-by-day history is only for what you sell or search for.

## 0.4.0

- **New: the undercut check.** At the auction house, the **Your auctions** panel lists what you have up. **Check** looks up each item's current listings (one search at a time, as the game allows) and marks each auction as still the lowest, the only one up, sold, or **undercut**, by how much.
- **Cancel** on an auction takes it down: press it twice, and the second press says what deposit you lose. It comes back to you, ready to post again lower.
- Opens beside the auction house (left of it; the shopping lists sit on the right), anywhere with `/auctionmate check`, or from Esc > Options > AddOns > AuctionMate.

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
