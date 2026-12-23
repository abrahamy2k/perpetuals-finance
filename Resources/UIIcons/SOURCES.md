# UI icons (dock, Home actions, Wallet, balance eye)

These are the icons of the original Home design in Figma. They come from **Tabler Icons** (https://tabler.io/icons), MIT licence, copyright (c) 2020 to present Paweł Kuna. The licence is reproduced in `LICENSE`.

**Format.** Outline, 2 pt stroke on a 24 × 24 grid, round caps and joins, `stroke="currentColor"`, no fill.
- The dock originals were 32 pt frames with a 2.67 pt stroke; they were scaled to 24 with a 2 pt stroke.
- The eye original was 20 pt with a 1.57 pt stroke; it was scaled to the 24 grid with a 2 pt stroke.
- The paths are otherwise unchanged.

| File | Tabler name | Use | Figma node | Library component |
|---|---|---|---|---|
| home.svg | home | Dock · Home | 448:1508 | Icon / tabler / home (1711:3017) |
| markets.svg | chart-bar | Dock · Markets | 448:1511 | Icon / tabler / chart-bar (1711:3024) |
| positions.svg | history | Retired from the dock on 21 Dec 2026 (replaced by stack-2.svg) | 448:1513 | Icon / tabler / history (1711:3031) |
| stack-2.svg | stack-2 | Dock · Positions (21 Dec 2026) | not in the design file: verbatim from `@tabler/icons` 3.60.0, `icons/outline/stack-2.svg`, tarball SHA-1 `08b184e39c188a2bea18a3417de5e862f279a8f7`, file SHA-256 `729d3e264f4e2e9670cd86f4531141baa78eb94e975198228a8167c8a1eb0572` | Icon / tabler / stack-2 |
| wallet.svg | wallet | Dock · Wallet | 448:1515 | Icon / tabler / wallet (1711:3038) |
| plus.svg | plus | Dock + (New trade), Home and Wallet "Add funds" | 448:1523 | Icon / tabler / plus (1711:3045) |
| send.svg | send | Home and Wallet "Send" | 448:1319 | Icon / tabler / send (1711:3052) |
| trade.svg | arrows-exchange-2 | Home "Trade" | 448:1325 | Icon / tabler / arrows-exchange-2 (1711:3059) |
| eye.svg | eye | Hide balance | 448:1307 | Icon / tabler / eye (1711:3066) |

## Use
- **iOS:** add each SVG to the asset catalog as a template image ("Preserve Vector Data" on), then `Image("home")`. Colour comes from `.foregroundStyle`. Each button still needs its `.accessibilityLabel`: "Home", "Markets", "Positions", "Wallet", "New trade", "Add funds", "Send", "Trade", "Hide balance".
- **Web:** inline the SVG; it takes the text colour through `currentColor`.

The show balance state (eye off) has no icon in the design file; it still uses SF `eye.slash`.

## Banner icons (21 Dec 2026)
Verbatim from `@tabler/icons` 3.60.0 (`icons/outline/`), tarball SHA-1 `08b184e39c188a2bea18a3417de5e862f279a8f7`, MIT (`LICENSE` here). Outline, 2 pt stroke on 24, round caps and joins.

| File | Tabler name | Use | SHA-256 | Library component |
|---|---|---|---|---|
| circle-check.svg | circle-check | Banner Kind=Confirmation, Kind=Event (take profit, stop loss) | `321fb0a26939c8bb1674e8a62c90d0538db23cbb9c46d4c1cce25e0ea313d5bd` | Icon / tabler / circle-check |
| info-circle.svg | info-circle | Banner Kind=Outcome (rejected, not sent) | `bf4377dff0aaaddf1676a4bb7292f90f1102f19daaca7021331ba6a191317c1c` | Icon / tabler / info-circle |
| alert-triangle.svg | alert-triangle | Banner Kind=Event, liquidated (stroke in risk/danger) | `92a951d8e90c1b1d986449e74a8b2e1c52982dc3dbe09b141ac11990420408f4` | Icon / tabler / alert-triangle |

## Sheet and navigation icons (23 Dec 2026)
From `@tabler/icons` (`icons/outline/`), MIT (`LICENSE` here), the same files the web demo uses. Outline, 2 pt stroke on 24, drawn at 20 pt inside a 44 pt glass circle.

| File | Tabler name | Use |
|---|---|---|
| x.svg | x | Close button of every sheet |
| chevron-left.svg | chevron-left | Back button of every pushed screen |
