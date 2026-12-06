# AuctionMate

Help at the auction house in World of Warcraft: Forever. Put something up for sale and AuctionMate suggests a price just under the lowest listing, says what the usual price is, and warns you before you post far too low.

## What it does

- **Its own auction house window,** in place of the game's, for keyboard and mouse, controller, or touch. "Game's window" swaps to the game's for a visit.
- **Buy:** opens on what's still to buy on your shopping lists and what you looked at lately. Search, browse by kind, filter, and see how a price compares with the usual one.
- **Sell:** what's in your bags, with the price filled in: 1 copper under the lowest listing (or 5% under, or the same: your choice). If the lowest is your own, it matches it. It warns you when the price is far under the usual, or when a vendor would pay more.
- **My auctions:** what you have up, sold, or undercut and by how much, in one check. **Cancel** (press twice; it says what deposit you lose) takes one down.
- **Shopping lists:** named lists of things to buy, with how many you have and what's still to buy.
- **Shows what a craft costs and makes,** beside the profession window: each reagent's auction price, the whole cost, what the result sells for after the auction house's 5% cut, and the profit or loss.
- **Learns prices as you go.** The usual price is the middle of the lowest prices seen on each of the last 14 days. With JunkMate installed, its prices stand in for what AuctionMate hasn't seen.
- **Never posts, buys or cancels anything by itself.**
- **Stays out of Auctionator's way.** With Auctionator installed, AuctionMate does nothing at all.

## Settings

Esc > Options > AddOns > AuctionMate, or type:

| Command | What it does |
| --- | --- |
| `/auctionmate` | Open the settings |
| `/auctionmate on`, `/auctionmate off` | All of AuctionMate on or off: pricing, shopping lists, your auctions, crafting costs |
| `/auctionmate undercut` | 1 copper under, 5% under, or the same as the lowest listing |
| `/auctionmate warn` | The warning about low prices on or off |
| `/auctionmate check` | Your auctions, and which are undercut (at the auction house) |
| `/auctionmate window` | AuctionMate's own auction house window, or the game's |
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
- **[MailMate Forever](https://www.curseforge.com/wow/addons/mailmate-forever)** gives you a clean mail window: take everything in a press, and send to your own characters in a press.
- **[BagMate](https://www.curseforge.com/wow/addons/bagmate)** gives you a clean bank window and clean bags: move things in a press, put materials in all at once, and see what each of your characters keeps.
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
- **[SecondOpinion](https://www.curseforge.com/wow/addons/secondopinion)** records your fights, shows what to fix first with the evidence, and writes a report your own AI (Claude, ChatGPT, any chat) can coach you from.
- **[CooldownMate](https://www.curseforge.com/wow/addons/cooldownmate)** shows only your abilities on cooldown, in one bar you can drag anywhere, with a countdown. It works with macros and in fights.

## Installing

Copy this folder into `World of Warcraft\_forever_\Interface\AddOns\` as `AuctionMate`, restart the game, and enable AuctionMate on the character select screen.

## Developing

- `tools\Link-Addon.ps1` links this folder into the game's AddOns folder, so edits are live after `/reload`.
- `python tests/run.py` runs the tests (`pip install lupa` once). They run the addon in real Lua 5.1 against a fake of the game's API.

## Releasing

A tag starting with `v` makes GitHub package the addon, attach the zip to a GitHub release and upload it to CurseForge (project 1838071, `CF_API_KEY` repository secret).

## Licence

MIT. See `LICENSE`.
