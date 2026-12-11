-- Recorded sessions for the summary and window tests (log format: see Core.lua).
local F = {}

-- One hour, stopped. Expected values are worked out in summary_test.lua.
function F.farmSession()
  return {
    started = 1796700000, stopped = 1796703600, activeSeconds = 3600,
    character = "Testy", realm = "", class = "DRUID", faction = "Alliance",
    level = 40, xp = 1000, xpMax = 100000, levelStop = 40, xpStop = 1811, xpMaxStop = 100000,
    moneyStart = 0, moneyStop = 2055,
    totals = { kills = 3, loots = 6, money = 55, items = 14, xp = 811, kinds = {} },
    names = { [259267] = "Plains Coyote", [259046] = "Freshwater Crocolisk" },
    zones = { [2548] = "Riverglades" },
    mobs = {},
    log = {
      "K|10|259267|36|2548|self|self:0.0,xp:0.1",
      "X|10|mob|141|259267",
      "L|12|mob|259267|36|2548|55|4306:2,5637:1|0|1",
      "L|20|skin|259267|36|2548|0|4304:1|0|1",
      "K|30|259267|37|2548|died|died:0.0",
      "K|40|259267|37|2548|self", -- older line without report chain
      "X|40|mob|150|259267",
      "L|42|mob|259267|37|2548|0|2592:3|0|1",
      "L|43|mob|259267|37|2548|0|2592:1|1|1", -- same corpse again
      "L|50|skin|259046|30|2548|0|4234:1|0|0", -- someone else's kill
      "L|60|mine|1735|0|2548|0|2772:2|0|0",
      "L|70|mine|1735|0|2548|0|2772:1|1|0", -- same node again
      "L|80|mob|259267|36|2548|0|3164:1,9999:1|0|1", -- no vendor price; item still loading
      "Q|90|123|500|2000",
      "X|90|quest|500|123",
      "X|95|other|20|0",
    },
  }
end

-- A short session with one kill.
function F.smallSession(started)
  return {
    started = started, stopped = started + 600, activeSeconds = 600,
    character = "Testy", realm = "", class = "DRUID", faction = "Alliance", level = 40, xp = 0, xpMax = 100000,
    totals = { kills = 1, loots = 1, money = 0, items = 1, xp = 0, kinds = {} },
    names = { [259267] = "Plains Coyote" }, zones = { [2548] = "Riverglades" }, mobs = {},
    log = { "K|5|259267|36|2548|self|self:0.0", "L|7|mob|259267|36|2548|0|4306:1|0|1" },
  }
end

return F
