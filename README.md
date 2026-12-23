<p align="center">
  <img src="logo-512.png" alt="Hammer & Dust logo" width="128" height="128">
</p>

<h1 align="center">Hammer &amp; Dust</h1>

<p align="center"><b>Vendor, auction house or disenchant?</b> A World of Warcraft addon that tells you in every tooltip which one pays more, shows the odds and value of every disenchant result, adds a one-click merchant window, and scans the whole auction house without freezing the game.</p>

<p align="center">WoW Forever (modern client, Interface 16001, level 60) · English &amp; French · v1.5.1</p>

<p align="center"><a href="https://www.curseforge.com/wow/addons/hammer-and-dust-auction-scanner">Download on CurseForge</a></p>

---

![The merchant window: what to sell and what to disenchant](gallery/hd-1-merchant.png)

## Features

- **Fast full scan**: the whole auction house in one `C_AuctionHouse.ReplicateItems` request, read in small slices (coroutine jobs), so the game never freezes. One full scan every 15 minutes (server limit), with a countdown.
- **A tab of the auction house window**, next to Buy / Sell / Auctions, or a standalone window with `/hd`.
- **Price list**: searchable, sortable list of every scanned item: min, median, quantity, auctions, trend, data age.
- **Item card**: min / median / long moving average lines, volume bars, trend arrow, % change over 1 / 7 / 30 days.
- **Tooltips**: `min (median)`, quantity on sale, trend and freshness, then Vendor / AH net / Disench. for your stack and the **Best** choice. Hold **Shift** for the disenchant materials. Show all of it, a compact version or only the lines you pick, always or only while holding a key.
- **Disenchant value** from the vanilla tables (with the Forever rule for green weapons ilvl 21-30), refined by your own disenchants.
- **Bags tab**: best choice and total for every item in your bags.
- **Warnings** with configurable thresholds: old or missing prices, few listings, undercut, minimum gain over the vendor price.
- **Optional tooltip cleanup**: hides the game's "Sell Price" line and shortens the blue group-trade text.
- **Merchant window**: what to sell (Sell all, right-click to exclude, Excluded list to restore) and, for enchanters, what to disenchant in one click on the icon (secure button: the item is only used if the spell waits for a target and the slot still holds it).
- **Disenchant odds**: hold Shift to see each possible result with its chance, quantity and value.
- Coin icons, grey items ignored (optional), minimap button, addon compartment entry, Options > AddOns entry.

## Screenshots

![Tooltip: vendor, auction house or disenchant, and the best choice](gallery/hd-2-tooltip-best.png)

![Hold Shift: every disenchant result with its chance and value](gallery/hd-3-disenchant-odds.png)

![The Hammer & Dust tab in the auction house](gallery/hd-4-ah-tab.png)

![Item card with its price history](gallery/hd-5-item-graph.png)

![Bags tab: the best choice for everything you carry](gallery/hd-6-bags.png)

![Posting window](gallery/hd-7-post.png)

![Options](gallery/hd-8-options.png)

## Installation

1. Download the latest release zip from the [Releases](../../releases) page (or from [CurseForge](https://www.curseforge.com/wow/addons/hammer-and-dust-auction-scanner)).
2. Extract it so that the `HammerAndDust` folder ends up in `World of Warcraft/_forever_/Interface/AddOns/`.
3. In game, open the auction house, click the **Hammer & Dust** tab and start a scan.

## Commands

| Command | What it does |
|---|---|
| `/hd` | Opens or closes the window |
| `/hd scan` | Full scan (auction house open) |
| `/hd bags` | Bags tab |
| `/hd options` | Options |
| `/hd <item link>` | This item's history |
| `/hd test` | Fake data until `/reload` (real data untouched) |
| `/hd compact` | Compacts the history now |
| `/hd reset` | Erases this realm and faction's data |
| `/hd debug` | Prints the window layout (for bug reports) |

Formerly developed as MarketPulse (renamed: the name is taken on CurseForge). `/hammerdust` works too.

## How the data is stored

One packed string per item and per realm-faction: `day,min,median,avg,qty,auctions;...`. Daily records for 14 days, then one per week, removed after 90 days. Prices are in copper.

## Known limits

- The full scan returns no seller names on Forever, so Hammer & Dust counts auctions, not sellers.
- The Forever auction houses are separate per faction: so are the prices.
- When Hammer & Dust has no price for an item and Auctionator is loaded, Auctionator's price is used (read only).

## Privacy

No chat or addon messages, no network access. Data is saved only in your own `SavedVariables`.

## More addons from the same author

- [Bag Rat](https://github.com/Blaeste/BagRat): bags, bank and inventory sorting, with quest items marked keep or toss.

## License

MIT, see [LICENSE](LICENSE). Changes: [CHANGELOG.md](CHANGELOG.md).
