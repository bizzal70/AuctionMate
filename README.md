# AuctionMate

Help at the auction house in World of Warcraft: Forever. Put something up for sale and AuctionMate suggests a price just under the lowest listing, says what the usual price is, and warns you before you post far too low. **New: let an AI pick your gear.** With SecondOpinion, the Upgrades tab shows the gear for sale that your AI's plan wants, with the AI's own picks first.

## What it does

- **Its own auction house window,** in place of the game's, for keyboard and mouse, controller, or touch. "Game's window" swaps to the game's for a visit.
- **Tips for new players,** one at a time: a short line says what to do on the page, with a gold frame around the button it means. The Tips button shows them again.

With a controller, tooltips keep off the window: beside it where there is room. Where there isn't, as on a handheld, a strip along the bottom of the window says what the cursor is on: an item in the game's own words, or what a button does. **X** opens an item's whole tooltip, and X again puts it away. This page uses the Xbox names: on a PlayStation controller A is Cross, B is Circle, X is Square and Y is Triangle, and on a Nintendo one A and B, and X and Y, are the other way around.

- **Tooltips keep clear of the prices.** They open beside the window and say what a piece of gear changes for you; hold Shift for the game's own comparison. The Buy panel says it too, next to the Buy button.
- **Buy:** opens on what's still to buy on your shopping lists and what you looked at lately. Search, browse by kind, filter, and see how a price compares with the usual one.
- **Sell:** what's in your bags, with the price filled in: 1 copper under the lowest listing (or 5% under, or the same: your choice). If the lowest is your own, it matches it. It warns you when the price is far under the usual, or when a vendor would pay more.
- **My auctions:** what you have up, sold, or undercut and by how much, in one check. **Cancel** (press twice; it says what deposit you lose) takes one down.
- **Shopping lists:** named lists of things to buy, with how many you have and what's still to buy.
- **Upgrades:** the best buy for every gear slot, for your talents and your gold. Set the most you'd spend, and choose best value or the biggest upgrade. A slot with nothing to buy says why: too dear, a few levels away, or something as good is in your bags. If you have a SecondOpinion plan, what it wants comes first (see below). As you go down the list, the strip along the bottom says what each item gives your character, what you give up, and its real cost once a vendor has paid you part of it back. Press **What to look for** for a short cheat sheet of the stats to look for and the ones to skip. Press **For: you** to shop for another of your characters: what you buy is kept as theirs, and MailMate has it ready to send.
- **Shows what a craft costs and makes,** beside the profession window: each reagent's auction price, the whole cost, what the result sells for after the auction house's 5% cut, and the profit or loss.
- **Learns prices as you go.** The usual price is the middle of the lowest prices seen on each of the last 14 days. With JunkMate installed, its prices stand in for what AuctionMate hasn't seen. A price seen only once says how old it is ("last seen 12 days ago"), and prices older than 30 days aren't used. Your own listings never count as a price. Gear with a random ending ("of Magic", "of the Bear") has a price for each ending.
- **Says which of your characters can use gear,** on its tooltip: on blue (rare) gear and better, who can wear it and what it changes for each of them. On green and white gear, which drops all the time, just one short "Upgrade for" line, and only when one of your other characters would wear it. At the auction house every piece of gear gets the lines. Options can show them on all gear, or turn them off.
- **Never posts, buys or cancels anything by itself.**
- **Stays out of Auctionator's way.** With Auctionator installed, AuctionMate does nothing at all.

## Let an AI pick your gear (with SecondOpinion)

[SecondOpinion](https://www.curseforge.com/wow/addons/secondopinion) is a free coach addon by the same author. It watches how you play and writes a report you give to any AI (ChatGPT, Claude, Gemini or another). Together with AuctionMate:

1. **The report lists real gear for sale.** For each gear goal in your plan ("Chest, item level 18 or better"), AuctionMate hands SecondOpinion the items on your realm that fit: what each one changes, its usual price, and how much gold you have.
2. **Your AI chooses.** It picks the best items for your talents and your budget and writes them into its answer.
3. **Paste the answer back, and the Upgrades tab leads with the AI's picks,** marked **AI pick**, with AuctionMate's best few beside them. Each item's tooltip says why it was chosen. Buy results that meet your plan are marked **Plan**.

AuctionMate only suggests gear you can wear now, at or above the goal's item level, and better for your talents than what you wear. It never suggests a step back, like less Strength for a Retribution paladin or leather for a paladin in mail. Each character has its own plan.

Without SecondOpinion, the Upgrades tab shows the best buy for each slot by your talents, and everything else in AuctionMate works the same.

## Settings

Esc > Options > AddOns > AuctionMate, or type:

| Command | What it does |
| --- | --- |
| `/auctionmate` | Open the settings |
| `/auctionmate on`, `/auctionmate off` | All of AuctionMate on or off: pricing, shopping lists, your auctions, crafting costs, and its tooltip lines |
| `/auctionmate undercut` | 1 copper under, 5% under, or the same as the lowest listing |
| `/auctionmate tooltip` | The auction price on item tooltips on or off (shown when JunkMate or Auctionator isn't installed, since they show one) |
| `/auctionmate warn` | The warning about low prices on or off |
| `/auctionmate check` | Your auctions, and which are undercut (at the auction house) |
| `/auctionmate window` | AuctionMate's own auction house window, or the game's |
| `/auctionmate lists` | Your shopping lists (they also open with the auction house) |
| `/auctionmate upgrades` | The Upgrades tab: the best gear to buy for each slot; your SecondOpinion plan's goals come first |
| `/auctionmate craft` | Cost and profit beside the profession window on or off |
| `/auctionmate scan` | Read the open auction house's prices now (once every 15 minutes; JunkMate's read when it's installed) |
| `/auctionmate scan auto` | Read it every time it opens, on or off |
| `/auctionmate errors` | Errors AuctionMate noted; `errors copy` opens them ready to paste into a bug report |
| `/auctionmate debug` | Version and key facts, to paste into a [bug report](https://github.com/bizzal70/AuctionMate/issues) |

## Good to know

- Prices are kept per realm and faction, since each faction has its own auction house.
- **Nothing is sent anywhere.** Prices are saved on your own computer with the game's other saved settings. Your AI only sees the report if you give it to them.

## Found a bug?

If something goes wrong, AuctionMate notes the Lua error and says so in chat once. Type `/auctionmate errors` to see what it noted, or `/auctionmate errors copy` to open it ready to copy (Ctrl+C), then paste it into a comment on the addon's CurseForge page or an [issue on GitHub](https://github.com/bizzal70/AuctionMate/issues). Read it first: it can name items or characters. `/auctionmate errors clear` empties the log.

## More from this author

Other small addons for World of Warcraft: Forever, all free:

- **[Bizzal's Forever Toolkit](https://www.curseforge.com/wow/addons/bizzals-forever-toolkit)** installs all of these at once with the CurseForge app, and shows in one window which you have, what each adds to the others, and when one needs updating.
- **[MailMate Forever](https://www.curseforge.com/wow/addons/mailmate-forever)** gives you a clean mail window: take everything in a press, and send to your own characters in a press.
- **[BagMate](https://www.curseforge.com/wow/addons/bagmate)** gives you a clean bank window and clean bags: move things in a press, put materials in all at once, and see what each of your characters keeps. Gear your SecondOpinion plan wants gets its own group.
- **[GatherLog](https://www.curseforge.com/wow/addons/gatherlog)** remembers ore, herbs, fishing pools, skinning spots, chests and rares across all your characters, and guides you back to the best spots.
- **[MouseTip](https://www.curseforge.com/wow/addons/mousetip)** shows tooltips at your mouse cursor, or in a corner of the screen when you use a controller.
- **[JunkMate](https://www.curseforge.com/wow/addons/junkmate)** sells junk and repairs at vendors, makes room for loot when your bags are full, and tidies your bank.
- **[AltGlance](https://www.curseforge.com/wow/addons/altglance)** shows all your characters at a glance: level, gold, rested and where you left them, with a profession planner that says what to send to whom.
- **[SwiftQuest](https://www.curseforge.com/wow/addons/swiftquest)** accepts quests and hands them in as soon as you talk to the quest giver, without ever choosing a reward for you, and points out which reward is an upgrade.
- **[SessionRecap](https://www.curseforge.com/wow/addons/sessionrecap)** keeps a running tally of your play session: gold, experience per hour, quests, gathering and loot.
- **[MacroKit](https://www.curseforge.com/wow/addons/macrokit)** adds ready-made macros for your class and spec, for all nine classes, and never overwrites your own.
- **[ZoomPad](https://www.curseforge.com/wow/addons/zoompad)** puts big + and - buttons on screen that zoom the camera, made for handheld touchscreens like the Legion Go and Steam Deck.
- **[GamepadMacros](https://www.curseforge.com/wow/addons/gamepadmacros)** adds ready-made macros for controller players, on a PC or a handheld like the Legion Go or Steam Deck: heal yourself, use a quest item, eat and drink, save and wear gear, leave a group, emotes.
- **[FDR - Flight Data Recorder](https://www.curseforge.com/wow/addons/fdr-flight-data-recorder)** times every flight-master flight and counts your next one down to landing.
- **[TalentMate](https://www.curseforge.com/wow/addons/talentmate)** picks a leveling talent build for your class and the tree you want, from Forever community guides, and says which talent to take with each new point, and why.
- **[SecondOpinion](https://www.curseforge.com/wow/addons/secondopinion)** records your fights, shows what to fix first with the evidence, and writes a report your own AI (Claude, ChatGPT, any chat) can coach you from. Its plan picks your gear: first at the auction house with AuctionMate, and grouped first in your bags with BagMate.
- **[RangeShade](https://www.curseforge.com/wow/addons/rangeshade)** shades action buttons red when your target is out of range, and flashes them when they're ready again.
- **[CooldownMate](https://www.curseforge.com/wow/addons/cooldownmate)** shows only your abilities on cooldown, in one bar you can drag anywhere, with a countdown, and your missing buffs above it. It works with macros and in fights.

## Installing

Copy this folder into `World of Warcraft\_forever_\Interface\AddOns\` as `AuctionMate`, restart the game, and enable AuctionMate on the character select screen.

## Developing

- `tools\Link-Addon.ps1` links this folder into the game's AddOns folder, so edits are live after `/reload`.
- `python tests/run.py` runs the tests (`pip install lupa` once). They run the addon in real Lua 5.1 against a fake of the game's API.

## Releasing

A tag starting with `v` makes GitHub package the addon, attach the zip to a GitHub release and upload it to CurseForge (project 1838071, `CF_API_KEY` repository secret).

## License

MIT. See `LICENSE`.
