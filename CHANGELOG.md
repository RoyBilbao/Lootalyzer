# Changelog

## 0.1.0 (first public release)

- Records farming sessions: kills (own and others'), loot from mobs, skinning, mining, herbalism, fishing,
  chests and opened items (clams, boxes), gold, XP from kills, quests and other sources, quests turned in.
- Session window (minimap button or `/lz show`): list of all sessions and a detail page per session with
  totals, value per hour, mobs with their drops, gathering and other sources, and all items.
- Start and stop sessions from the window; the running session updates live every second.
- Small movable window for the running session (clock, value, value per hour, kills, XP per hour,
  start/stop), switched with the arrow buttons; it remembers its position.
- Item values: best price (default), auction house price or vendor price. Auction prices come from
  Auctionator if it is installed (after the 5 % auction house cut); without it, vendor prices are used.
- Delete sessions from their page (with confirmation) or with `/lz delete <n>`.
- English and German, following the game client or chosen in the settings. Names of mobs and objects
  are kept per client language.
- Settings window: cogwheel next to the window title, right click on the minimap button or `/lz settings`.
