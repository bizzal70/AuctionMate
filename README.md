# AuctionMate

Help at the auction house in World of Warcraft: Forever. Put something up for sale and AuctionMate suggests a price just under the lowest listing, says what the usual price is, and warns you before you post far too low.

## What it does

- **Suggests a price for what you sell.** On the auction house's Sell tab, put an item in the slot: once the game has looked up the current listings, AuctionMate says in large letters under the Post button what to price it at: 1 copper under the lowest listing (or 5% under, or the same: your choice). If the lowest listing is your own, it suggests matching it instead of undercutting you. Type that price and the line turns green. AuctionMate never types into the game's price box itself: an addon doing that makes the game block its own windows ("blocked from an action only available to the Blizzard UI").
- **Says what the item usually goes for.** A line under the suggestion shows the lowest listing right now and the usual price: the middle of the lowest prices AuctionMate has seen on each of the last 14 days, with how many days it rests on. With only one price to go on it says "last seen" instead of "usual". For items it hasn't seen lately, JunkMate's auction prices (from the last 30 days) stand in when JunkMate is installed.
- **Warns before you post too low.** The line turns red when your price is under half the usual, or when a vendor would pay more than the auction would after the auction house's 5% cut.
- **Shows what a craft costs and makes.** Beside the profession window, for the recipe you've picked: each reagent's auction price, the whole craft's cost, what the result sells for after the auction house's 5% cut, and the profit or loss. Reagents without a price yet are named rather than guessed.
- **Shopping lists.** Named lists of things to buy, with how many you want. They show how many you already have in your bags, what's still to buy and roughly what it costs. At the auction house, **Search** runs the game's own search for an item and **Search next** steps through what's still needed; you buy in the game's Buy tab as usual. The crafting panel's "Add the reagents to a shopping list" fills a list from a recipe. Add items by typing a name or shift-clicking an item into the box.
- **Says which of your auctions are undercut.** The Your auctions panel lists what you have up; **Check** looks up each item's listings and marks each as the lowest, the only one, sold, or undercut and by how much. **Cancel** (press twice; it says what deposit you lose) takes one down so you can post it again lower.
- **Learns prices as you go.** Every search you make at the auction house is remembered. Without JunkMate, AuctionMate also reads the whole auction house when you open it (the game allows that once every 15 minutes); with JunkMate installed, JunkMate does that read and AuctionMate uses its prices.
- **Never posts anything itself.** You still press Post.
- **Stays out of Auctionator's way.** With Auctionator installed, AuctionMate does nothing at all (Auctionator has its own selling and crafting views), so the two never fight.

## Settings

Esc > Options > AddOns > AuctionMate, or type:

| Command | What it does |
| --- | --- |
| `/auctionmate` | Open the settings |
| `/auctionmate on`, `/auctionmate off` | All of AuctionMate on or off: pricing, shopping lists, your auctions, crafting costs |
| `/auctionmate undercut` | 1 copper under, 5% under, or the same as the lowest listing |
| `/auctionmate warn` | The warning about low prices on or off |
| `/auctionmate check` | Your auctions, and which are undercut (at the auction house) |
| `/auctionmate lists` | Your shopping lists (they also open with the auction house) |
| `/auctionmate craft` | Cost and profit beside the profession window on or off |
| `/auctionmate scan` | Read the open auction house's prices now (once every 15 minutes; JunkMate's read when it's installed) |
| `/auctionmate scan auto` | Read it every time it opens, on or off |
| `/auctionmate debug` | Version and key facts, to paste into a [bug report](https://github.com/bizzal70/AuctionMate/issues) |

## Good to know

- Prices are kept per realm and faction, since each faction has its own auction house.
- **Nothing is sent anywhere.** Prices are saved on your own computer with the game's other saved settings.

## Found a bug?

If something goes wrong, AuctionMate notes the Lua error and says so in chat once. Type `/auctionmate errors` to see what it noted, or `/auctionmate errors copy` to open it ready to copy (Ctrl+C), then paste it into a comment on the addon's CurseForge page or an [issue on GitHub](https://github.com/bizzal70/AuctionMate/issues). Read it first: it can name items or characters. `/auctionmate errors clear` empties the log.

## More from this author

Other small addons for World of Warcraft: Forever, all free:

- **[Bizzal's Forever Toolkit](https://www.curseforge.com/wow/addons/bizzals-forever-toolkit)** installs all of these at once with the CurseForge app, and shows in one window which you have, what each adds to the others, and when one needs updating.
- **[JunkMate](https://www.curseforge.com/wow/addons/junkmate)** sells junk and repairs at vendors, makes room for loot when your bags are full, and shows vendor, auction and disenchant prices on tooltips.
- **[GatherLog](https://www.curseforge.com/wow/addons/gatherlog)** remembers ore, herbs, fishing pools, skinning spots, chests and rares across all your characters, and guides you back to the best spots.
- **[AltGlance](https://www.curseforge.com/wow/addons/altglance)** shows all your characters at a glance: level, gold, rested and where you left them.
- **[SessionRecap](https://www.curseforge.com/wow/addons/sessionrecap)** keeps a running tally of your play session: gold, experience per hour, quests, gathering and loot.
- **[SwiftQuest](https://www.curseforge.com/wow/addons/swiftquest)** accepts quests and hands them in as soon as you talk to the quest giver, without ever choosing a reward for you.
- **[MouseTip](https://www.curseforge.com/wow/addons/mousetip)** shows tooltips at your mouse cursor.
- **[RangeShade](https://www.curseforge.com/wow/addons/rangeshade)** shades action buttons red when your target is out of range.
- **[MacroKit](https://www.curseforge.com/wow/addons/macrokit)** adds ready-made macros for your class and spec, for all nine classes, and never overwrites your own.
- **[GamepadMacros](https://www.curseforge.com/wow/addons/gamepadmacros)** adds ready-made macros for controller players: heal yourself, use a quest item, save and wear gear, leave a group, emotes.
- **[ZoomPad](https://www.curseforge.com/wow/addons/zoompad)** puts big + and - buttons on screen that zoom the camera, made for handheld touchscreens.
- **[FDR - Flight Data Recorder](https://www.curseforge.com/wow/addons/fdr-flight-data-recorder)** times every flight-master flight and counts your next one down to landing.
- **[TalentMate](https://www.curseforge.com/wow/addons/talentmate)** picks a leveling talent build for your class and the tree you want, from Forever community guides, and says which talent to take with each new point, and why.

## Installing

Copy this folder into `World of Warcraft\_forever_\Interface\AddOns\` as `AuctionMate`, restart the game, and enable AuctionMate on the character select screen.

## Developing

- `tools\Link-Addon.ps1` links this folder into the game's AddOns folder, so edits are live after `/reload`.
- `python tests/run.py` runs the tests (`pip install lupa` once). They run the addon in real Lua 5.1 against a fake of the game's API.

## Releasing

A tag starting with `v` makes GitHub package the addon, attach the zip to a GitHub release and upload it to CurseForge (project 1838071, `CF_API_KEY` repository secret).

## Licence

MIT. See `LICENSE`.
