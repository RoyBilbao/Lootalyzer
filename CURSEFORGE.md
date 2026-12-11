<!-- Text for the CurseForge project page (everything below this line). -->

**Lootalyzer** records your farming sessions in WoW Forever and shows you, right in the game, what they were
worth: gold per hour, which mobs dropped what, and how much your gathering brought in.

## Features

- **Start a session, farm, stop it.** Lootalyzer records kills, loot, gold, skinning, mining, herbalism,
  fishing, chests and opened items (clams, boxes), XP and quests.
- **Session overview:** all sessions at a glance with duration, total value, value per hour, kills and XP.
- **Details per session:** mobs with kills and drops, gathering sources by name (ore veins, herbs, fishing
  by zone), every item with count and value.
- **Live:** the running session updates every second while the window is open.
- **Small window:** a compact, movable view of the running session with a start/stop button, for
  keeping an eye on your gold per hour while you play.
- **Item values:** best price, auction house price or vendor price. With
  [Auctionator](https://www.curseforge.com/wow/addons/auctionator) installed, its scanned auction prices are
  used (after the 5 % auction house cut). Auctionator is optional; without it, vendor prices are used.
- **English and German**, following your game client or chosen in the settings.

## How to use

- Click the bag button at the minimap (or type `/lz show`) to open the window.
- Press **Start session** at the top, farm, then **Stop session**.
- The arrow next to the close button switches to the small window; its arrow goes back.
- Settings: the cogwheel next to the window title, a right click on the minimap button, or `/lz settings`.

## Commands

| Command | |
|---|---|
| `/lz start`, `/lz stop` | start or stop a session |
| `/lz show` | open the window |
| `/lz settings` | open the settings |
| `/lz` | status of the running session |
| `/lz list` | sessions in the chat |
| `/lz mobs [n]` | mobs of a session in the chat |
| `/lz delete <n>` | delete session n |
| `/lz errors [clear]` | show recorded Lua errors (please include them in bug reports) |

## Notes

- Made for **WoW Forever** (interface 16001).
- All data stays on your computer (SavedVariables `Lootalyzer.lua`); nothing is sent anywhere.
- Bug reports and ideas are welcome in the comments.
