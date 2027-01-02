# AuctionMate

## 1.24.1

- **Fixed: something you put up for sale could get lost while prices were being read.** The Post button now says "Reading prices, one moment..." and comes back by itself.
- **If a post doesn't go through, it says so clearly:** "Not posted: the auction house didn't answer. Press Post again." It checks that the item is still in your bags first.
- **Fixed: long messages at the bottom of the window were cut off.** They now take two lines, and stay put while you move around.
- **Fixed: with a controller, the box at the bottom could tell about another item than the one you're on.** The mouse pointer, resting unseen over the list, got in the way.

## 1.24.0

- **"Buy these" adds only what you're short of.** With 6 Clam Meat in your bags or bank and 1 needed, it stays off your shopping list. Each press after the first is for one more craft, and a reagent goes on the list once you run short of it.
- **Shopping lists count what's in your bank too,** so you don't buy what you already own. Before, only your bags counted.
- When everything missing comes from a vendor, it says so under the button: "Nothing added: a vendor sells the rest".
- **The Sell tab shows full item names.** The list is a little wider, and a long name takes a second line. Before, "Handstitched Leather Belt" and "Handstitched Leather Pants" both read "Handstitched Leath...".

## 1.23.0

- **The cost and profit panel now says when a press worked,** right under its buttons: "Added to List 1", "Planned for your alts" or "Taken out of the bank". Press again and it counts along. Before, only chat said so, often behind the window.

## 1.22.6

- **Fixed: without JunkMate, some auction prices could be far too high.** AuctionMate could read the auction house before the game had sent the whole list, miss the cheap listings and keep an overpriced one. It now waits until the list is complete. (With JunkMate installed, JunkMate does the reading: update that to 0.58.3 for the same fix.)
- When a read still finds less than half of what it usually does, prices from the last week are no longer raised by it. Three such reads in a row and it takes the auction house to be that empty.
- If your last read was one of those, its prices are forgotten once. Open the auction house and wait for "Auction prices read" to fill them in again.

## 1.22.5

- **Fixed: the controller's yellow arrow could float outside the window** when a list was scrolled with the mouse wheel or the scroll bar. The cursor now moves along to the nearest line you can see.

## 1.22.4

- **GatherLog can show AuctionMate's prices:** what an ore or herb is worth, right above it when you're close enough to gather it (GatherLog 0.39.0).
- **Easier to find in the game's addon list:** it now sits under one heading with the other addons, Bizzal's Forever Toolkit.

## 1.22.3

- **Fixed: with a controller connected, the chat box could lose the keyboard while you were typing,** and your next keys opened windows instead. The check that frees a stuck controller now waits until you are done typing.

## 1.22.2

- **With a controller, the shopping list's box just asks for an item name.** Before, it also said to shift-click one, which a controller can't do.
- The strip along the bottom keeps its headings with the text under them.
- The page with errors for a bug report says when something takes a keyboard, and that a screenshot of it helps just as much.

## 1.22.1

- **"Get these from my bank" says how much of it is there:** "all of them" or "some of them". Before, only the color of the words told you.
- American spelling throughout.

## 1.22.0

- **What an upgrade really costs you.** Gear you've outgrown can be sold to a vendor, so part of the price comes back. On the Upgrades tab, an item's details now say so: "Real cost 30 silver: a vendor pays 20 silver when you sell it later." With a controller it's on the strip along the bottom, with nothing to press.
- **"Best value" goes by it.** Of the upgrades that are nearly as good as the biggest one, it picks the one that costs least in the end. The price you pay now still has to be within your limit, and the list and the total still show that price.

## 1.21.0

- **The Upgrades list remembers items between visits.** The first look still has to load everything from the game, which can take a few minutes. After that, AuctionMate knows what each piece of gear is, and only new items have to load. For your own character it still checks the promising ones with the game, to be sure you can use them.
- **It no longer gives up when the game goes quiet.** After about two minutes without news, the list stopped loading and looked finished when it wasn't. Now it says how many items it's waiting for, and keeps trying while the page is open.
- What it remembers is thrown away when the game gets a new build, so changed items are read again.

## 1.20.0

- **Is it good for me, and what do I give up?** On the Upgrades tab, an item's details now start with that: "Good for Shadow: +4 Intellect (mana, crits)", then what you lose and what it replaces. With a controller it's on the strip along the bottom as you move down the list, with nothing to press.
- **"What to look for":** a short cheat sheet for your character. Look for, also good, fine but don't pay for it, and skip. Move onto a line and the strip says what each stat in it does.
- It goes by your talents, and by the other character's when you're shopping for one of them. The order is the one AuctionMate judges gear by, from Wowhead's WoW Forever guides; what each stat does comes from the game itself.
- **At level 60** it also says how far you are towards what raid bosses need ("Hit chance 3% of 17%"), with talents like Precision counted in.
- **When your TalentMate build and the points you've spent disagree,** the page says so, and one press goes by the other. The Upgrades tab and item tooltips follow, and your choice is kept for that character.
- The bar at the bottom says what A really does on the Upgrades tab: "Find it on Buy", "Shop for them", "Switch".
- The heading says who it's looking for while the list loads.
- **Attack Power counts for Arms and Fury warriors.** Their guides only name Strength, so gear with Attack Power was treated as a small change.
- The strip along the bottom no longer flickers while the list loads.
- **The Upgrades list keeps going until it's done.** It gave up after a few seconds without news from the game; now it waits longer, and skips items that aren't for sale.
- **Look again keeps what it found** until each item has been judged again, so a good buy no longer drops off the list while the game loads it.
- A cheap upgrade you can wear within three levels comes before one that's over your limit.
- **Only real items are suggested.** An item with random endings ("of the Bear") was also judged without its ending, at the price of its cheapest one, so the list could offer armor that nobody was selling.
- Spell Power and Spell Damage are added up for damage casters: "+1 Spell Damage", not "+3 Spell Damage, -2 Spell Power".
- "Nothing given up" now means exactly that: a small loss, like Fire Resistance, is named.
- **Spell Power counts for every healer.** For Holy paladins and Restoration druids it was treated as a small change.

## 1.19.0

- **Shop for your other characters.** On the Upgrades tab, press **For: you**, choose one of your characters, and see the best buy for each of their gear slots, by the gear, level and talents they had when you last played them. It works start to finish with a controller.
- **What you buy for them is kept as theirs.** The slot says "in your mail", "mail it" or "mailed", so you don't buy it twice. With MailMate 1.6.0, Quick send has it ready to go; without it, a line in chat at the mailbox says who it's for.
- **Something in your bags they could use** shows too, if it can still be mailed. Press it to set it aside for them.
- Tips and the Buy page say what an item does for the character you're shopping for, not for you, and red words mean that they can't use it yet.
- Changed your mind? Press the slot twice and it looks for another.
- **It knows which characters you have.** The game is asked who is on your account, and a deleted character leaves AuctionMate's lists by itself, and what was saved about them is erased.
- New file: needs a full restart of the game (not just /reload).
- **A two-hander or a shield, never both.** When the best main hand uses both hands, nothing is offered for the other one, and the total counts only what they can wear together.
- **What an item costs you is never cut off.** On the list, a loss ("-32 Armor") comes right after the main gain.
- **New items load faster.** AuctionMate asked the game for the same items again and again before moving on to the next.
- **An empty slot lists only what helps,** most useful first. "Frost Damage" no longer shows as a gain for a paladin.
- The controller's cursor goes to the first item once the list has filled, even when that takes a few seconds.
- Log in to a character once with AuctionMate on, so their gear is known. Each visit to the auction house starts with you.

## 1.18.0

- **Tips for new players, one at a time.** The first time you use the auction window, a short tip along the bottom says what to do on the page you're on, with a gold frame around the button it means. "Got it" (X on a controller) shows the next one, and each tip comes only once. Tips have their own space, so nothing is covered.
- **Tips button** at the top of the window: see a page's tips again, or press it while one shows to stop them. If you already had the addon, tips stay away until you press it.

## 1.17.0

- **Upgrades works without a plan.** The tab now shows the best buy for every gear slot, for your talents. If SecondOpinion has a plan for you, its gear goals and your AI's picks still come first, with the other slots under them.
- **Best for your gold.** Press Less or More to set the most you'd spend on one item: it starts at all you have, and goes up to any price. "Show" switches between best value (the cheapest that's nearly as good as the best) and the biggest upgrade. All of it with the D-pad and A.
- **An empty slot says why:** "from 14g" (the cheapest upgrade is over your limit), "at 24" (the first one you grow into), "in your bags" (you own something as good), or that nothing for sale beats what you wear.
- **"of the Bear" and "of Magic" count on their own.** Each random ending is judged by its own stats, at its own price.
- Only gear that was there when prices were last read is offered, at that price. An AI pick that's gone says "not for sale now".
- **Only the damage your spells do counts.** "Frost Damage" is worth nothing to a warlock, but counted like Spell Power, on tooltips too. Now fire and shadow count for Demonology, frost and arcane for a Frost mage, and so on.
- Gear the game won't let you wear (it needs a profession, or a weapon you haven't trained) isn't offered.
- With a two-hander it won't suggest a one-hander or something for your other hand.
- **The strip along the bottom is always there with a controller.** It says what the cursor is on. It used to go away when the window sat at the side of the screen. X still shows the whole tooltip, beside the window when there's room.
- Press an item to find it on the Buy tab. If its price changed since prices were read, or it's gone, it says so, and Upgrades uses the new price.
- **Finding one thing ignores your Buy filters,** from Upgrades, My auctions and shopping lists. A level filter could hide the very item you asked for. Your filters are kept for your next search.
- Just after login it could say "No better for your other characters" before their gear had loaded. Now it waits for it.
- The tab says what all its suggestions cost together, and looks again by itself when a price read finishes.

## 1.16.0

- **Each random ending has its own price.** An Oak Mallet "of Magic" and one "of the Bear" are different things, but shared one price: the lowest of any. Now each keeps its own, on tooltips, the Sell tab, "Against usual" and Upgrades.
- **Sell compares like with like.** "Lowest now" and the suggested price only look at the same ending. The others are still listed, marked "other version".
- **When none like yours is for sale, it says so,** with what the other versions cost. No price is filled in from them; "Like others" takes theirs with one press, and the controller's cursor starts there.
- Prices you already have are kept, as the lowest of any version. The new ones fill in with the next full read of the auction house and as you look at listings.

## 1.15.0

- **Shorter tooltips in the auction window.** Instead of who can use a thing and who it's no better for, one line names only the characters it helps: "Better for", or "Later" when somebody grows into it. Tooltips elsewhere keep the full lines.
- **Every character is compared.** With more than five others, the rest were left out.
- With SwiftQuest 0.13.1 and JunkMate 0.53.1, their lines no longer repeat "For you" or tell you how to sell what you're about to buy.

## 1.14.0

- **What a thing is, always in sight.** With a controller and no room beside the window for a tooltip, as on a handheld, the window has a strip along the bottom that says what the cursor is on: an item in the game's own words, or what a button does. Nothing to press and nothing covered. For gear it also says better or worse for you, and which of your characters could use it. With room beside the window, the tooltip sits there. **X Details** opens an item's whole tooltip, with what your other addons add to it; X again puts it away.
- **The game's "Equipped" tooltip no longer lies on top of the window** unless you hold Shift or asked for details with X.

## 1.13.0

- **Tooltips no longer cover the prices.** The game puts its "Equipped" tooltip on top of the auction house window when there is no room beside it. That one is now hidden, and the item's own tooltip says what it changes for you: better or worse, the stats, and what it takes the place of. Hold Shift as you point at an item to see the game's comparison anyway.
- **The item's tooltip stays beside the window,** level with its top, so it doesn't jump as you go down a list. A wide one is made a little smaller to fit. With the window set to large there may be no room beside it: the tooltip then goes under the row you're on, at the left, and leaves the prices in view.
- **The Buy panel says "For you: Better" or "Worse",** with the stats, under the Buy button, and which of your other characters it's better for.
- **Shorter tooltips.** Characters an item is worse for share one line. What you're already wearing no longer lists who could use it.
- "Against usual" has no heading when there is nothing to compare with.
- The button pictures in the hints are bigger, and a Back button no longer says "Back" twice.

## 1.12.0

- **With a controller, the hints at the bottom say what each button does right now,** and change as you move: "A Buy", "Y Post", not "A choose, Y green button".
- **Pictures that match your controller:** Cross and Circle on a PlayStation controller, A and B on an Xbox one, and Nintendo's letters on theirs. They are the game's own pictures. The Y picture on green buttons follows your controller too; it could stay an Xbox Y before.

## 1.11.8

- **Shopping lists with a controller:** "Search next" on the game's own auction window no longer changes that window itself. It only asks the auction house, and the game shows the results. Changing the game's window from an addon can stop the controller's buttons working until a /reload.
- If the game's Buy tab isn't open, it tells you to open it to see the results.
- When the auction house is busy, pressing "Search next" again searches for the same item, not the one after it.

## 1.11.7

- **Your own line in "On your characters" always uses your own name.** It used to switch between "Benno (you)" and "Benno Oakhill (you)" from one recipe to the next, depending on whether AltGlance had you down as holding a reagent.

## 1.11.6

- Characters you deleted (and removed in AltGlance, JunkMate, MailMate or BagMate) are gone from "Usable by" and "Upgrade for" on tooltips too.

## 1.11.5

- Upgrades, just after login: it waits for the game to load what you wear. It said "you wear 0" and called gear goals you already meet open.
- Sell: the "Have" heading is no longer cut off.
- Buy says "1 kind of thing found", not "1 kinds".

## 1.11.4

- **Protection keeps its shield.** For a Protection warrior or paladin, a two-handed weapon (or anything else that takes the shield's place) is no longer called better or listed under Upgrades, however its stats add up. Its comparison says "no shield".

## 1.11.3

- Cost and profit: "Get these from my alts" shows only when your alts hold something that gets you more. It showed for every recipe.
- With everything in hand, the other button says "Buy more", not "Buy these".
- Things vendors always have (spring water, thread) use the vendor's price, marked "vendor", and stay off your auction house shopping list: chat names them instead. AuctionMate learns them when you open a vendor's shop.

## 1.11.2

- Cost and profit: a material the game hadn't loaded yet gets its name a moment later, not "item 2672".
- "Upgrade for" uses full names when two of your characters share a first name, and doesn't show on the gear you're wearing.
- A row's tooltip keeps up with its row: after the list changed, the old item's tooltip stayed over the new one.

## 1.11.1

- Cost and profit: picking another recipe in CraftingMate shows its figures at once. For up to half a second the last recipe's costs stood beside the new one.

## 1.11.0

- Less on loot tooltips: the "Usable by" lines (which of your characters can use gear, and what it changes for each) now show only on blue gear and better. Green and white gear gets one short "Upgrade for" line, and only when one of your other characters would wear it. At the auction house every piece of gear still gets the full lines.
- The Options row cycles: blue and better (the new default), all gear, or off.

## 1.10.1

- Chat lines now start with the suite's gold-brown name color, the same as the rest of Bizzal's Forever addons.
- The Options window's ticks and outlines use the suite's gold-brown, like the other addons' Options.
- Under the hood: a chat line given a number or nothing no longer causes a Lua error.
- Under the hood: README's "More from this author" list refreshed (handhelds like the Legion Go, current descriptions).
- Under the hood: when something inside the addon goes wrong, the error log keeps every answer the code was giving back (a function returning a gap, like 1, nil, 3, lost the 3).

## 1.10.0

- **Lighter gear tooltips:** the "Usable by" lines are worked out once per item and kept, instead of comparing the item with every character's gear each time a tooltip shows. They start afresh when your gear, talents or level change, and after 30 seconds at most. The auction list's "better for" marks now also catch up at once after a level-up.

## 1.9.0

- **Your own sales no longer pull the usual price down.** Each thing you put up was noted as that day's lowest price, so with "5% under" the usual price crept down a little every day you sold. Only other people's listings count now.
- **Old prices say how old they are.** A price from a full read of the auction house weeks ago used to look current. Now it says "last seen 12 days ago" (on tooltips, in Sell, Buy, shopping lists and Upgrades), and prices older than 30 days aren't used at all. Prices saved before this version have no date: they're used as before, and let go after 30 days or at the next full read.
- **Off means off.** `/auctionmate off` (or the options) now also hides AuctionMate's lines on item tooltips: the auction price and "Usable by". With Auctionator installed, "Usable by" still shows.
- `/auctionmate` help: Upgrades is the gear your SecondOpinion plan wants, and `/auctionmate errors` is listed.

## 1.8.0

- **Auction prices on item tooltips:** "Auction (usual over 5 days) 12s 40c each", and what the stack is worth. With JunkMate or Auctionator installed they show the price instead, so you never see two. `/auctionmate tooltip`, or the options, turns it off.
- **Selling keeps your place (controller):** after you sell all of an item, the cursor goes to the next item in the list instead of back to the top. Selling part of a stack keeps it on that item.

## 1.7.5

- **No cost and profit panel left floating on its own.** With CraftingMate, if its window closed while the game's profession window stayed open (unseen), the panel showed by itself beside nothing. It now hides.

## 1.7.4

- **Look again works every time.** Since 1.7.1 a look in the background (or SecondOpinion asking for the gear list) could stop the one Look again started, so the button seemed to do nothing. Looks asked for at the same time now share one run, and everyone who asked gets the answer.
- **An AI pick shows once.** After you bought it, the same item was listed twice (AuctionMate knew it by its number and by its full link).
- **Gear you already have says "in bags"** in the Wear column, and its tooltip says to equip it to meet the goal.

## 1.7.3

- Without SecondOpinion, the Upgrades tab says plainly what it adds: an AI that picks your gear from what's for sale, free from the same author (SecondOpinion 0.11.0 or later on CurseForge).

## 1.7.2

- **Items for an empty slot show their stats** ("+3 Strength, +2 Stamina (empty slot)") instead of only "fills an empty slot", on the Upgrades tab, in tooltips and in SecondOpinion's report, so rings and necklaces can be compared and your AI can choose between them.

## 1.7.1

- **A fuller gear list for SecondOpinion's report.** After login AuctionMate keeps looking, a few seconds apart, until the items the game was still loading are in, instead of stopping after the first look.

## 1.7.0

- **Your AI's gear picks come first.** When the plan you pasted into SecondOpinion 0.11.0 names items for a gear goal, the Upgrades tab shows them at the top of that goal, marked "AI pick", with the best few AuctionMate found beside them. Their tooltips say they're your AI's pick.
- **SecondOpinion's report lists the gear for sale** that meets each goal (up to 6 each), so the AI you ask chooses from real items and prices on your realm.

## 1.6.6

- **Upgrades only lists gear you can wear now.**
- **No more odd picks:** an item that lowers your main stat (Strength for Retribution) or is a lighter armor than you wear there (leather or cloth for a paladin in mail) is left out, like Light Leather Pants, Phoenix Pants or Woodworking Gloves for a Ret paladin.
- Goal headings are shorter, so "(you wear 19)" is no longer cut off.

## 1.6.5

- **No doubled tooltip lines.** With SecondOpinion 0.10.0, SecondOpinion writes the "meets your plan" lines on every item tooltip, so AuctionMate's own copy of them is left out.

## 1.6.4

- **Only plan marks in the Buy results.** The green + (better for one of your characters) is gone: the blue "Plan" mark from your SecondOpinion plan is the only one. The Buy list also draws faster without it.

## 1.6.3

- **Each upgrade's tooltip says why it was picked**, in a few short lines: the plan goal it meets ("your plan wants Main hand item level 22+ (you wear 19); this is 25"), what it adds for your path ("Good for Retribution: +4.0 damage per second, +4 Strength"), and your plan's own reason for that goal. The Buy results' tooltips say the same.

## 1.6.2

- **Upgrades now follow your SecondOpinion plan, for the character you're on.** SecondOpinion (0.9.4 or later) owns the plan: the tab lists its gear steps ("Main hand, item level 22 or better"), what's for sale that meets each one and suits your talent path, and which goals you already meet ("Done"). Switch characters and it shows that character's plan.
- **Plan marks in the Buy results follow the same goals** (blue "Plan"); the gold "Best" marks are gone.
- No plan, or no gear steps in it: the tab says how to ask your AI for them. The "For:" button for other characters is gone.

## 1.6.1

- **Much less lag on the Upgrades tab.** It looked through every priced item again every 2 seconds while the game was still loading thousands of them, and asked the server for all of them at once. Now it only asks about gear your class can wear, at most 120 items a time, remembers what it already worked out, and looks again only a few times while that's getting somewhere.
- **Random-stats items ("of the Eagle") seen only by their number are left out:** without their stats they showed as an upgrade for an empty slot.
- **The tab always opens for you.** Another character is shown only after pressing For, and the header says so in orange ("another character, not you").

## 1.6.0

- **New Upgrades tab: gear for sale that beats what you wear, for the way you're going.** It looks through every item AuctionMate (or JunkMate) has a price for and lists, slot by slot, what's better than what you wear, what it changes, its price, and whether you can wear it now or in a few levels ("at 24"). Press one to find it on the Buy tab. "For:" switches to your other characters.
- **Judged by your talent path, not just your class.** The path is the build TalentMate follows for you (even before the points are spent), else the talent tree with the most points, else your class's usual leveling spec. Stats count by the stat priority in Wowhead's WoW Forever guide for that spec (the same as SecondOpinion uses), so a caster staff is an upgrade for a Holy paladin and not for a Retribution one.
- **Your SecondOpinion plan's gear goals are marked.** A plan item like "Main hand, item level 25" puts matching gear first on the Upgrades tab, marks it **Plan** in blue in the Buy results, and says so in its tooltip.
- **Best picks in the Buy results:** the top upgrade for a slot is marked **Best** in gold.
- The green + on the Buy list and the "Usable by" tooltip lines now also judge by each character's path, and the tooltip says which ("Bertha as Retribution").

## 1.5.2

- **In CraftingMate 0.2.0 or later, cost and profit is part of its window**: a column at its right that moves, sizes and closes with it, and the controller reaches its buttons. Anywhere else it floats beside the profession window as before.

## 1.5.1

- **With CraftingMate, the cost and profit panel sits beside its window** and follows the recipe you pick there.

## 1.5.0

- **With BagMate, the recipe list is in the bank window** (its Recipes tab), where the controller reaches it: choose a recipe, then Take for one craft. The separate list beside the bank stays away then; without BagMate, or with the game's own bank window, it shows as before.

## 1.4.1

- **The recipe list beside the bank no longer takes the controller.** It took the cursor at every bank visit, so the bank window seemed stuck until B closed the list. The bank window keeps the controller now; press the list with the mouse or by touch.
- **Only recipes your bank can help with are listed** (and any you asked for at the crafting window). With none, the list stays away.

## 1.4.0

- **Easier to read: what an item would change for your other characters.** Each character gets a line of their own with a verdict on the right (Better, About the same, Worse), the stats below it (gains green, losses red), and what it would replace.
- **What matters first:** damage per second for weapons, then the stats that class uses most. Tiny changes such as resistances fold into a gray "(+1 small change)".
- **A stat the game names twice is counted once** ("-1 Shadow Resistance" showed twice).
- **"Log in once to compare" is one quiet gray line at the bottom.**
- **A green + on an item's picture in the auction list** when it's better than what one of your characters wears (you too). Hover it to see who.

## 1.3.0

- **Recipe reagents at the bank.** When you open your bank, a list beside it shows your recent recipes (the last 8 you looked at in a profession window). Press one to take what one more craft needs out of the bank. Each row says what it takes and how many the bank has.
- **"Get these from my bank" away from the bank** now puts that recipe at the top of the bank's list (marked "you asked for this") instead of taking things out by itself when the bank opens.

## 1.2.0

- **What a piece of gear would change for each of your characters.** Under "Usable by", each of your other characters who can use it gets a line like "Benno: +3.1 damage per second, -2 Strength, +6 Stamina", against what they wear in that slot (the weaker ring or trinket; both hands for a two-hander). Green is all better, red all worse, yellow mixed. Handy before buying on a bank alt.
- Each character's worn gear is remembered when you play it (and when you change gear), so log in once on each character after updating. Until then the tooltip says "Log in once to compare".

## 1.1.0

- **Buy list tooltips show the full item without opening it.** Rest the pointer (or the controller) on a row for half a second and AuctionMate quietly looks up its auctions, then the tooltip shows the whole item, "of Shadow Protection" stats included. It never asks while a search or an item is open, or in a fight, and each item is looked up once.
- **Sort: level.** The sort button now also sorts the Buy list by the level needed to use each item, highest first (cheapest first within a level).
- A tooltip could fail to show if the window hadn't been placed on screen yet.

## 1.0.13

- **The controller cursor does less in the background:** it only looks the window over while a controller is in use, and once a second (not four times) while it stays on one button.
- **The controller recorder only notes things while a controller is in use.**

## 1.0.12

- **"Usable by" names in class colors.**
- **Full stats in the Buy results' tooltips:** the game's own tooltip for a group of auctions leaves out the stats of items like "…of Healing". AuctionMate now shows the whole item, from an auction of it you've looked at before or from one your characters have (AltGlance). Until then, the tooltip says to press the item to see each auction's full stats.

## 1.0.11

- **Get these from my bank:** the crafting panel has a new button when your bank holds reagents your bags are short of. Each press takes one craft's worth out of the bank, and only what's missing. At the bank it happens straight away; anywhere else, AuctionMate remembers it and takes them out the next time you open your bank. It turns green when the bank has everything that's missing, and hovering over it shows what it would take.

## 1.0.10

- **An on/off switch for "Usable by":** in AuctionMate's options (Esc, Options, AddOns, AuctionMate). It's on unless you turn it off.

## 1.0.9

- **"Usable by" on gear tooltips:** armor and weapons now say which of your characters on this realm and faction can use them ("Usable by: you, Bertha"). They also say who can use them later and from what level ("Later: Tankie at 12"), or that none of them can. It goes by class (armor type, shields, weapon kinds) and level. AuctionMate remembers each character you log in with, and with AltGlance installed it knows all of them straight away. Nothing is added until it knows at least two of your characters.

## 1.0.8

- **A Level column in the Buy results:** the level a character needs to use each item, in red when it's above your level. It's left blank for items anyone can use.

## 1.0.7

- **The D-pad reaches the Buy filters:** with the filters open, the D-pad goes into them from the category list or the top bar, instead of skipping between the two. From the filters, Left goes back to the category list.

## 1.0.6

- **Smaller saved data:** at login, prices older than two weeks are forgotten even for items you never searched again, and so are the records kept under an empty realm name from before AuctionMate worked the name out. Recent prices stay.
- **Smoother searching:** each new page of search results is read on its own and added to the list. Before, the whole search was read again with every page.
- **Lighter beside a profession window:** the cost and profit panel only works the figures out again when the recipe, a price or your bags change (and every 5 seconds regardless). Before, it did so twice a second.
- **Errors from other addons cost less:** when another addon errors over and over, AuctionMate no longer reads the full error trace each time.

## 1.0.5

- **The button on the game's Settings page closes that window cleanly.** It now presses the Settings window's own Close button, as you would, instead of closing it from the addon. Closing it from an addon could leave the controller stuck afterwards.

## 1.0.4

- **No controller notes in chat, ever.** The test switch (/padlog) is gone, so the controller lines can't fill your chat any more, even if you had turned them on while testing. The record is still kept quietly in the saved data. Chat only speaks up if the controller really is stuck, to say how to free it.

## 1.0.3

- **No controller notes in chat.** The controller record is still kept quietly in the saved data, so a stuck controller can be tracked down. Type **/padlog on** to see the notes in chat as well, and **/padlog off** to hide them again.

## 1.0.2

- **Controller record, for testing:** while you test, the chat shows what the controller is doing: each button layer the game turns on or off and which code asked for it, the ring menu opening and closing, and this window taking the controller and letting it go. Every line is also kept in the saved data, and anything left stuck is saved with the lines before it. Type **/padlog off** to stop the chat lines (they are still kept) and **/padlog on** to see them again. TalentMate, MailMate, AuctionMate and BagMate all keep the record, and only one of them writes to chat.

## 1.0.1

- **Closed in a fight:** the game is told the window has gone as soon as the fight is over, which frees the controller's buttons and the X prompt (before, the screen had to be tapped).
- **The game's yellow pointer** is put away if it stays on screen after the window closes.
- Y passes over a grayed-out green button.

## 1.0.0

- **AuctionMate's own auction house window,** in place of the game's and of the panels beside it: Buy, Sell, My auctions and Shopping lists, one tab each.
- **For a controller, a touchscreen, or a keyboard and mouse.** Rows and buttons are large for a thumb or small for a mouse (the Size button); lists scroll by wheel, finger, stick or the bar at the right. LB and RB change tabs.
- **Buy** opens on what's still to buy on your shopping lists and what you looked at lately. Filters as the game has them, and "Against usual" says how a price compares when several days of prices back it up.
- **Sell** lists what's in your bags and fills the price in for you: it's AuctionMate's own box, so nothing of the game's is touched. You still press Post.
- **My auctions** checks every one for undercuts in one press, and can take one down.
- The bags close when the window opens, as Sell lists what is in them (a setting keeps them open).
- "Game's window" swaps to the game's for a visit; `/auctionmate window` turns AuctionMate's off.
- **Y presses the green button** (Post, Buy, Search, Check for undercuts, Find it) from anywhere in the window. With a controller, the button Y will press shows a Y.
- **The D-pad goes where you look:** Up and Down keep to the same column, Left and Right to the same row, back the way you came returns you, and lists scroll row by row.

## 0.11.0

- **Suggests the price instead of typing it in.** AuctionMate typing your price into the game's own sell window made the game block its windows afterwards ("AuctionMate has been blocked from an action only available to the Blizzard UI", seen at the profession window). Now it says the price in large letters under the Post button ("Price it at 9s 74c", 1 copper under the lowest listing) and you type it; the line turns green when you have.
- **The price note sits under the Post button,** clear of the game's Deposit and Total Price lines (it was printed on top of them).
- **The Shopping lists and Your auctions window is wider,** its tabs as wide as their names, and its buttons as wide as their words: on a handheld's larger text the tabs ran together and "Search next" ran off the edge.

## 0.10.3

- **Clearer crafting buttons:** "Buy these: add to shopping list" and "Get these from my alts: plan it here", each explained when you hover it. The one that helps most lights up: green on "Get these from my alts" when your other characters hold enough to make more than you can alone, gold on "Buy these" when nobody has the reagents.

## 0.10.2

- The crafting panel is wider, so full character names fit on a handheld's larger text ("Bettina Oakdale (you)", not "(y..."). "Plan this craft here" fits on its button (it spilled out of the panel); hover it for what it does. The total reads "All together (mailed to one)".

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
