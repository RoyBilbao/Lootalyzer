# Lootalyzer

World of Warcraft addon for WoW Forever: records farming sessions (kills, loot, gold, gathering, XP, quests)
and evaluates them in game, valuing items with Auctionator prices when Auctionator is installed.

## Install

Copy the folder `Lootalyzer/` to `World of Warcraft/_forever_/Interface/AddOns/` and `/reload`.

## Tests

The tests run the addon in a Lua VM (Node.js with fengari) against a small mock of the WoW client:

```
cd test
npm install
npm test
```

## Window

Click the bag button at the minimap (or `/lz show`): a list of all sessions; click one for its details
(mobs with drops, gathering, items). The bar at the top starts and stops a session and shows the running one
(click it for its details); its values follow the session every second while the window is open. "Delete" on a
session's page removes it after asking (not the running one). The arrow next to the close button switches to a
small movable window with the running session (clock, value, per hour, kills, XP/h, start/stop); its arrow goes
back to the large window.

## Settings

The cogwheel next to the window title, a right click on the minimap button or `/lz settings` opens the
settings. Item value: best (default: the highest price known, vendor or auction house), auction house price
(from Auctionator's scans, after the 5 % auction house cut; the vendor price where none is known) or vendor
price. Without Auctionator, vendor prices are used. Language: the game client's (default), English or German;
names of mobs and objects always come from the game client.

## Commands

`/lz start` · `/lz stop` · `/lz show` · `/lz settings` · `/lz` (status) · `/lz list` · `/lz mobs [n]` · `/lz delete <n>` · `/lz errors [clear]` · `/lz apis`

## License

MIT, see [LICENSE](LICENSE). Author: RoyBilbao.
