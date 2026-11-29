# Crafts With Benefits

[![Verify addon](https://github.com/olipayne/crafts-with-benefits/actions/workflows/ci.yml/badge.svg)](https://github.com/olipayne/crafts-with-benefits/actions/workflows/ci.yml)

Find a WoW Forever crafter, see the price with the reagents in your own bags, and agree where to meet. The finder combines recent Trade adverts, optional recipe referrals, and direct quotes from sellers taking work.

[Download the installable ZIP](https://github.com/olipayne/crafts-with-benefits/releases/latest) · [Recipe cards](https://olipayne.github.io/crafts-with-benefits/) · [Player feedback behind the design](research/player-feedback.md)

## Start playing

Unzip the release into `World of Warcraft/_forever_/Interface/AddOns/`. The manifest should be directly inside `CraftsWithBenefits/`. Reload the client UI. Open the addon compartment or type **/cwb**.

- **Buying** — choose **Professions → Tailoring**, type a role such as “alchemist”, search “Runecloth Bag”, or shift-click the item you want made. Alt+Shift+click on supported item links also opens the finder. The gear shortcut searches the item's slot. Check any item-specific restrictions in game. Select a result to see materials. Switch between your bags and full seller supply, compare by zone or total, then whisper or request the quote.
- **Crafting for resale** — select a current quote and open **Resale estimate**. Enter the expected sale proceeds after fees for the full output of one craft and the value of the materials you bring. The estimate deducts both your material value and the crafter’s quote.
- **Selling** — open your own profession windows once. Under **Shop**, set your fee in gold and meeting point, then open for 30 minutes. For a different fee on one recipe, select it and save the override. To supply a reagent yourself, set its per-unit gold price. Blank requires the buyer to bring it; zero supplies it free. Unit prices apply across your recipes. The Inbox shows recent matching Trade requests while you're open.
- **Booking** — **Orders** shows who brings each reagent, the agreed total and meeting point. The seller clicks **Accept & invite**. Accepted orders reserve seller stock for 15 minutes within the addon. Close the order after trade or cancellation. Players still carry out and confirm the actual trade in WoW.
- **Sharing** — select a recipe in Shop and choose **Share**. The copyable link contains its name and material list in the URL fragment. The static page gives guildmates a materials list and an in-game search command. Favorites, player names, quotes, and presence stay in game.

## How matching works

Choose **Scope: realm** in Find to switch to guild and WoW friends only. Changing scope clears cached leads and chat observations. Restricted searches use guild messages and direct requests to up to twelve online WoW friends outside your guild. Restricted shops return direct replies without permission to relay.

In realm mode, one search goes over the guild and custom addon channel. Open shops reply directly. Each seller returns up to six matches per query; use a more specific search to narrow broad terms. The buyer sends just the quantities contributed to that recipe. The seller computes a 90-second quote from their fee, unit prices, and unreserved bag stock.

With **Recipe referrals** enabled, the buyer may cache the recipe and its original deadline for up to 24 hours. When a later search matches, a peer can return up to three leads. A relayed lead cannot be relayed again. Select **Check availability** to get a direct response. Queries and direct lookup requests are rate-limited; outbound messages use a bounded queue. Trade-chat observations expire after ten minutes. This protocol has no external account or server dependency.

## Scope of the first release

Targets Forever interface 16001. The interface is partially localized. Quotes cover one craft with fixed, item-based required reagents. Alternative-reagent recipes and known bind-on-pickup outputs are skipped. Cooldowns, special workstations, exact distance, and layer reachability require player confirmation. Stored leads can remain visible after a shop closes. Orders are session-local and clear on reload. Web recipe cards are hosted on GitHub Pages and can also be served on Cloudflare as static files.

Lua simulations exercise direct and relayed discovery, full and partial supply, reservations and identity. A live two-player test is still needed for channel reach, invites, trade, and native layout. See the [comparison test](research/player-feedback.md#how-to-judge-improvement).

## Development

Run from the repository root with Lua 5.1 or LuaJIT and Python 3.

```sh
lua tests/exchange.lua
lua tests/client.lua
python3 scripts/package.py
```

The package appears in `dist/`. CI runs tests on both interpreters, checks the manifest, and verifies the release ZIP. A version tag matching the TOC runs release checks and attaches the installable ZIP to a GitHub release.

Contributions and reproducible bug reports are welcome. Include the client build, language, addon version, and whether you tested with one or two players. MIT licensed.

### Finding crafters before they install CWB

With only CWB installed, the buyer sends a login greeting on the shared profession channel. CWB matches the recipes other players share, keeps recently heard lists across reloads for 15 minutes, and can request a missing list from a recent peer advertising recipe data during a recipe search. A recipe match shows what the crafter knows. A recent sale advert or a current shop quote provides separate evidence that they are taking work. During an item search, CWB can also check a seller’s publicly linked profession book for a learned recipe. Gathering professions can appear as profession leads. Quotes require a supported recipe.

Choose **Professions** in Find or type a profession into the search box. When Linked Inn 1.6.x is loaded, the finder can also show professions from its local directory for your realm and faction, seen in the last 24 hours. A directory result can open a whisper. Recent Trade adverts and direct quotes rank ahead of directory entries. Directory entries stay on your client and respect the guild-and-friends filter. This integration requires no server, account or separate sign-up.

Profession names use the game’s localized labels when available. The navigation tabs, Search and Whisper use the client locale. Enchanting searches and common Trade phrases recognize English, French, German, Spanish, Italian, Portuguese, Russian, Simplified and Traditional Chinese, and Korean. Recipe names, slang and the remaining interface text have partial language coverage.

### Finding a specific enchant on a fresh client

Run `/cwb Crusader` or enter the enchant in Find. CWB checks recent Enchanting links posted by their owners in Trade or nearby yells, one book at a time while Find is visible. A learned recipe found in that seller's book gets a **Learned recipe verified** result with a whisper action. Prices and availability still come from the seller. Text-only offers matching the active search carry the Trade chat label.

In realm scope CWB also listens to profession announcements on LinkedInnSync without requiring Linked Inn on the buyer's client. These announcements establish a profession. An open CWB shop listens for public Linked Inn work requests for exact recipe IDs in its own learned book, including quantity, offered budget and who brings materials. Cancelled requests leave the inbox. Use `/cwb signal` to check how many profession announcements the listener accepted this session.
