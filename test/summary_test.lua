-- Summary: evaluation of a recorded session with vendor prices.
local W = dofile(TEST_DIR .. "/wow.lua")
local F = dofile(TEST_DIR .. "/fixtures.lua")
local check = W.check

W.loading[9999] = { name = "Mystery Item", quality = 2, sellPrice = 1000, icon = 134400 }

local function summarize()
  local LZ = W.start({ locale = "enUS", sessions = { F.farmSession() } })
  return LZ.summarize(LZ.db.sessions[1]), LZ
end

local function find(rows, key)
  for _, row in ipairs(rows) do
    if row.key == key or row.itemId == key then return row end
  end
end

W.test("totals", function()
  local s = summarize()
  local t = s.totals
  check("kills", t.kills == 3 and t.ownKills == 2, ("%d/%d"):format(t.kills, t.ownKills))
  check("loot windows (repeats not counted)", t.lootWindows == 6, t.lootWindows)
  check("items", t.items == 14, t.items)
  check("gold looted, quest gold apart", t.copper == 55 and t.questCopper == 2000)
  -- 2 silk 300 + fang 50 + thick 75 + wool 3*33 + 33 + heavy 60 + ore 2*150 + 150; heart and loading item 0
  check("item value", t.itemValue == 1067, t.itemValue)
  check("total", t.total == 3122, t.total)
  check("per hour (one hour)", t.totalPerHour == 3122 and t.xpPerHour == 811)
  check("xp", t.xp == 811 and t.xpMob == 291 and t.xpQuest == 500 and t.xpOther == 20)
  check("unpriced and pending", t.unpricedItems == 1 and t.pendingItems == 1)
  check("quests", t.quests == 1)
  check("kills by report", s.killsBy.self == 2 and s.killsBy.died == 1)
  check("zones", s.zones[1] == "Riverglades" and not s.running)
end)

W.test("mobs by name and level, XP matched to kills", function()
  local s = summarize()
  check("three rows", #s.mobs == 3, #s.mobs)
  local c36, c37, croc = find(s.mobs, "259267:36"), find(s.mobs, "259267:37"), find(s.mobs, "259046:30")
  check("order", s.mobs[1] == c36 and s.mobs[2] == c37 and s.mobs[3] == croc)
  check("coyote 36", c36.name == "Plains Coyote" and c36.kills == 1 and c36.ownKills == 1 and c36.lootWindows == 2
    and c36.skins == 1 and c36.xp == 141 and c36.xpPerKill == 141 and c36.copper == 55 and c36.itemValue == 425)
  check("coyote 37", c37.kills == 2 and c37.ownKills == 1 and c37.lootWindows == 1 and c37.xp == 150
    and c37.xpPerKill == 75 and c37.itemValue == 132)
  check("crocolisk skinned from a foreign kill", croc.kills == 0 and croc.skins == 1 and croc.skinsForeign == 1
    and croc.xpPerKill == nil and croc.itemValue == 60)
end)

W.test("drop rates per loot kind", function()
  local s = summarize()
  local c36 = find(s.mobs, "259267:36")
  local rates = {}
  for _, drop in ipairs(c36.drops) do rates[drop.kind .. ":" .. drop.itemId] = drop.rate end
  check("silk in 1 of 2 loot windows", rates["mob:4306"] == 0.5)
  check("leather in every skinning", rates["skin:4304"] == 1)
  local c37 = find(s.mobs, "259267:37")
  check("repeated window: rate capped at 100 %", c37.drops[1].rate == 1 and c37.drops[1].count == 4)
end)

W.test("gathering sources by object id", function()
  local s = summarize()
  check("one node row", #s.nodes == 1)
  local node = s.nodes[1]
  check("nodes and gathers", node.kind == "mine" and node.sourceId == 1735 and node.nodes == 1 and node.gathers == 2)
  check("items and value", node.items == 3 and node.itemValue == 450)
  check("drop rate", node.drops[1].rate == 1)
end)

W.test("items by value with sources", function()
  local s = summarize()
  check("first ore", s.items[1].itemId == 2772 and s.items[1].value == 450 and s.items[1].kinds[1] == "mine")
  check("then silk", s.items[2].itemId == 4306 and s.items[2].unitValue == 150 and s.items[2].source == "vendor")
  local heart, mystery = find(s.items, 3164), find(s.items, 9999)
  check("no vendor price", heart.unitValue == nil and heart.source == nil and heart.value == 0)
  check("still loading", mystery.unitValue == nil and mystery.source == "pending")
  local wool = find(s.items, 2592)
  check("wool from loot only", #wool.kinds == 1 and wool.kinds[1] == "mob" and wool.count == 4)
end)

W.test("an item that arrives later gets its value", function()
  local _, LZ = summarize()
  W.itemArrives(9999)
  local s = LZ.summarize(LZ.db.sessions[1])
  check("value", find(s.items, 9999).unitValue == 1000 and s.totals.pendingItems == 0)
  check("total", s.totals.total == 4122, s.totals.total)
end)

W.test("opened containers from this session's loot do not count twice", function()
  W.items[5524] = { name = "Thick-shelled Clam", quality = 1, sellPrice = 100, icon = 134432 }
  W.items[5504] = { name = "Tangy Clam Meat", quality = 1, sellPrice = 4, icon = 133972 }
  local session = F.smallSession(1796700000) -- silk 150
  session.log = {
    "L|1|item|5524|0|2548|0|5504:1|0|0", -- clam from the bags before the session: kept
    "L|5|fish|35591|0|2548|0|5524:2|0|0",
    "L|7|mob|259267|36|2548|0|5524:1,4306:1|0|1",
    "L|9|item|5524|0|2548|10|5504:2|0|0", -- opens the oldest looted clam (fishing)
    "L|11|item|5524|0|2548|0|5504:1|0|0",
    "L|13|item|5524|0|2548|0|5504:1|0|0",
    "L|15|item|5524|0|2548|0|5504:1|0|0", -- no looted clam left: one from the bags
  }
  local LZ = W.start({ locale = "enUS", sessions = { session } })
  local s = LZ.summarize(LZ.db.sessions[1])
  local clam, meat = find(s.items, 5524), find(s.items, 5504)
  check("clams looted 3, opened 3", clam.count == 3 and clam.opened == 3 and clam.value == 0, clam.value)
  check("meat counts", meat.count == 6 and meat.value == 24, meat.value)
  check("totals", s.totals.itemValue == 174 and s.totals.openedItems == 3 and s.totals.openedValue == 300
    and s.totals.total == 184, s.totals.itemValue)
  local mob = find(s.mobs, "259267:36")
  check("mob row without the clam value, drop kept", mob.itemValue == 150 and mob.drops[1].count == 1, mob.itemValue)
  local fish = find(s.nodes, "fish:map:2548")
  check("fishing row without the clam value", fish.itemValue == 0 and fish.items == 2, fish.itemValue)
  local opener = find(s.nodes, "item:5524")
  check("opened row: contents", opener.itemValue == 24 and opener.gathers == 5, opener.itemValue)
end)

W.test("running session: time so far", function()
  local LZ = W.start({ locale = "enUS", sessions = {} })
  W.slash("start")
  W.advance(1800)
  local s = LZ.summarize(LZ.session)
  check("running", s.running and s.seconds == 1800, s.seconds)
  check("nothing yet", s.totals.total == 0 and s.totals.totalPerHour == 0)
end)

W.test("formatting", function()
  local LZ = W.start(nil)
  check("money", W.plain(LZ.formatMoney(123456)) == "12g 34s 56c" and W.plain(LZ.formatMoney(0)) == "0c"
    and W.plain(LZ.formatMoney(500)) == "5s", W.plain(LZ.formatMoney(123456)))
  check("number", LZ.formatNumber(1234567) == "1,234,567" and LZ.formatNumber(999) == "999"
    and LZ.formatNumber(-1234) == "-1,234", LZ.formatNumber(-1234))
  check("duration", LZ.formatDuration(3725) == "1h 02m")
  check("level", LZ.formatLevel(-1) == "??" and LZ.formatLevel(0) == "?" and LZ.formatLevel(36) == "36")
end)
