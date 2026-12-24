-- Tracker: kills (report chain, merging), account-wide names, XP attribution.
local W = dofile(TEST_DIR .. "/wow.lua")
local check, fire, advance = W.check, W.fire, W.advance

local COYOTE = 259267
local A, B = W.creature(COYOTE, "AAAA"), W.creature(COYOTE, "BBBB")
local PLAYER = W.player.guid
local XP_LINE = "Plains Coyote dies, you gain 141 experience."

-- Starts a session in a fresh client; returns the namespace.
local function begin(db)
  local LZ = W.start(db)
  W.slash("start")
  return LZ
end

local function target(guid, extra)
  local info = { guid = guid, name = "Plains Coyote", level = 36, combat = true }
  for k, v in pairs(extra or {}) do info[k] = v end
  W.setUnit("target", info)
  fire("PLAYER_TARGET_CHANGED")
end

-- K lines of the running session, with t replaced by 0 (t depends on the clock)
local function kills(LZ)
  local out = {}
  for _, line in ipairs(LZ.session.log) do
    if line:sub(1, 2) == "K|" then out[#out + 1] = (line:gsub("^K|%d+|", "K|0|")) end
  end
  return out
end

local function logText(LZ) return table.concat(LZ.session.log, "\n") end

-- Report chain ---------------------------------------------------------------------

W.test("all reports of one death make one K line, rewritten when a late report comes", function()
  local LZ = begin()
  target(A)
  fire("PARTY_KILL", PLAYER, A)
  advance(0.1)
  fire("CHAT_MSG_COMBAT_XP_GAIN", XP_LINE)
  advance(0.1)
  fire("UNIT_DIED", A)
  advance(1)
  check("written after 1 s", #kills(LZ) == 1, logText(LZ))
  advance(3.0) -- the loot window takes 0.6 s (see W.lootWindow)
  W.lootWindow({ { guid = A, itemId = 4306, count = 2 } })
  local k = kills(LZ)
  check("one line with the chain", #k == 1 and k[1] == "K|0|259267|36|2548|self|self:0.0,xp:0.1,died:0.2,loot:4.8",
    logText(LZ))
  local t = LZ.session.totals
  check("one kill, own", t.kills == 1 and t.killsOwn == 1 and LZ.session.mobs["259267:36"].own == 1)
end)

W.test("XP line before PARTY_KILL: the kill takes the GUID", function()
  local LZ = begin()
  fire("CHAT_MSG_COMBAT_XP_GAIN", XP_LINE)
  advance(0.3)
  target(A)
  fire("PARTY_KILL", PLAYER, A)
  advance(1)
  local k = kills(LZ)
  check("one line, level known", #k == 1 and k[1] == "K|0|259267|36|2548|self|xp:0.0,self:0.3", logText(LZ))
  check("entries", LZ.session.totals.kills == 1 and LZ.session.mobs["259267:36"].kills == 1)
end)

W.test("GUID after the line was written: line rewritten, own kill moved", function()
  local LZ = begin({ npcNames = {} })
  LZ.db.npcNames = {} -- name unknown: npcId 0
  fire("CHAT_MSG_COMBAT_XP_GAIN", XP_LINE)
  advance(1.5)
  check("written without GUID", kills(LZ)[1] == "K|0|0|0|2548|xp|xp:0.0", logText(LZ))
  advance(0.5)
  target(A)
  fire("PARTY_KILL", PLAYER, A)
  advance(1)
  local k = kills(LZ)
  check("rewritten", #k == 1 and k[1] == "K|0|259267|36|2548|self|xp:0.0,self:2.0", logText(LZ))
  check("own on the right entry", LZ.session.totals.killsOwn == 1 and LZ.session.mobs["259267:36"].own == 1)
  check("name-only entry removed", LZ.session.mobs["0:0"] == nil)
end)

W.test("two mobs of the same name dying together stay two kills", function()
  local LZ = begin()
  target(A)
  fire("PARTY_KILL", PLAYER, A)
  target(B)
  fire("PARTY_KILL", PLAYER, B)
  advance(0.1)
  fire("CHAT_MSG_COMBAT_XP_GAIN", XP_LINE)
  fire("CHAT_MSG_COMBAT_XP_GAIN", XP_LINE)
  advance(1)
  local k = kills(LZ)
  check("two kills with xp each", #k == 2 and k[1]:find("self:0.0,xp:0.1$") and k[2]:find("self:0.0,xp:0.1$"),
    logText(LZ))
  check("totals", LZ.session.totals.kills == 2)
end)

W.test("a corpse seen many times is noted once", function()
  local LZ = begin()
  target(A)
  fire("PARTY_KILL", PLAYER, A)
  advance(0.5)
  W.units.target.dead, W.units.target.combat = true, false
  advance(2) -- the unit scan runs every 0.25 s
  local k = kills(LZ)
  check("seen once", #k == 1 and k[1]:match("self:0.0,seen:0.[5-8]$"), logText(LZ))
end)

W.test("a dead mob fought but killed by someone else counts as died", function()
  local LZ = begin()
  target(A)
  advance(0.3) -- scan: in combat, tapped by us
  W.units.target.dead, W.units.target.combat = true, false
  fire("UNIT_DIED", A)
  advance(1)
  local k = kills(LZ)
  check("died", #k == 1 and k[1]:find("|died|died:0.0", 1, true), logText(LZ))
  check("not own", (LZ.session.totals.killsOwn or 0) == 0)
end)

-- Account-wide names ----------------------------------------------------------------

W.test("names are learned and survive the session", function()
  local LZ = begin()
  target(A)
  check("learned", LZ.db.npcNames.enUS[COYOTE] == "Plains Coyote")
end)

W.test("mob never seen in this session: PARTY_KILL and XP line make one kill", function()
  local LZ = begin({ npcNames = { enUS = { [COYOTE] = "Plains Coyote" } }, locale = "enUS" })
  fire("PARTY_KILL", PLAYER, B)
  advance(0.1)
  fire("CHAT_MSG_COMBAT_XP_GAIN", XP_LINE)
  advance(1)
  local k = kills(LZ)
  check("one kill, level unknown", #k == 1 and k[1] == "K|0|259267|0|2548|self|self:0.0,xp:0.1", logText(LZ))
  check("totals", LZ.session.totals.kills == 1)
end)

W.test("without a learned name the same case gives two kills (known gap)", function()
  local LZ = begin()
  LZ.db.npcNames = {}
  fire("PARTY_KILL", PLAYER, B)
  advance(0.1)
  fire("CHAT_MSG_COMBAT_XP_GAIN", XP_LINE)
  advance(1)
  check("two kills", #kills(LZ) == 2, logText(LZ))
end)

W.test("XP line only: npcId from learned names", function()
  local LZ = begin({ npcNames = { enUS = { [COYOTE] = "Plains Coyote" } }, locale = "enUS" })
  fire("CHAT_MSG_COMBAT_XP_GAIN", XP_LINE)
  advance(1.5)
  check("npcId", kills(LZ)[1] == "K|0|259267|0|2548|xp|xp:0.0", logText(LZ))
end)

-- XP -------------------------------------------------------------------------------

W.test("kill XP from the chat line, the rest as other", function()
  local LZ = begin()
  target(A)
  fire("PARTY_KILL", PLAYER, A)
  fire("CHAT_MSG_COMBAT_XP_GAIN", XP_LINE)
  W.player.xp = W.player.xp + 141 + 20
  fire("PLAYER_XP_UPDATE", "player")
  advance(1)
  local text = logText(LZ)
  check("mob XP", text:find("X|%d+|mob|141|259267") ~= nil, text)
  check("other XP", text:find("X|%d+|other|20|0") ~= nil, text)
  check("totals", LZ.session.totals.xpMob == 141 and LZ.session.totals.xpOther == 20)
end)

-- Loot windows as the client sends them (traced in game, five kills) -----------------

local function lootLines(LZ)
  local out = {}
  for _, line in ipairs(LZ.session.log) do
    if line:sub(1, 2) == "L|" then out[#out + 1] = (line:gsub("^L|%d+|", "L|0|")) end
  end
  return out
end

local function killAndLoot(guid, slots, copper, opts)
  target(guid)
  fire("PARTY_KILL", PLAYER, guid)
  W.units.target.dead, W.units.target.combat = true, false
  advance(1.5)
  W.lootWindow(slots, copper, opts)
  W.units.target = nil
  advance(5)
end

W.test("coins only, credited after the window closed", function()
  local LZ = begin()
  killAndLoot(A, { { guid = A } }, 201)
  local l = lootLines(LZ)
  check("L line with the copper", #l == 1 and l[1] == "L|0|mob|259267|36|2548|201||0|1", table.concat(l, "\n"))
  check("loot in the chain", kills(LZ)[1]:find(",loot:", 1, true) ~= nil, kills(LZ)[1])
  check("totals", LZ.session.totals.money == 201 and LZ.session.totals.loots == 1)
end)

W.test("coins and an item (autoloot), coin slot cleared twice", function()
  local LZ = begin()
  killAndLoot(A, { { guid = A }, { guid = A, itemId = 4306, count = 2 } }, 199)
  local l = lootLines(LZ)
  check("one L line", #l == 1 and l[1] == "L|0|mob|259267|36|2548|199|4306:2|0|1", table.concat(l, "\n"))
end)

W.test("money already credited before the window closed", function()
  local LZ = begin()
  killAndLoot(A, { { guid = A }, { guid = A, itemId = 4018, count = 1 } }, 183, { money = "before" })
  local l = lootLines(LZ)
  check("one L line", #l == 1 and l[1] == "L|0|mob|259267|36|2548|183|4018:1|0|1", table.concat(l, "\n"))
end)

W.test("money that never arrives: the window is written after 2 s without it", function()
  local LZ = begin()
  killAndLoot(A, { { guid = A }, { guid = A, itemId = 4306, count = 1 } }, 150, { money = "never" })
  local l = lootLines(LZ)
  check("L line without copper", #l == 1 and l[1] == "L|0|mob|259267|36|2548|0|4306:1|0|1", table.concat(l, "\n"))
end)

W.test("five kills in a row: five L lines", function()
  local LZ = begin()
  local spawns = { "A1", "A2", "A3", "A4", "A5" }
  local copper = { 201, 235, 199, 346, 183 }
  for i, spawn in ipairs(spawns) do
    local guid = W.creature(COYOTE, spawn)
    local slots = { { guid = guid } }
    if i == 3 then slots[2] = { guid = guid, itemId = 4306, count = 2 } end
    if i == 5 then slots[2] = { guid = guid, itemId = 4018, count = 1 } end
    killAndLoot(guid, slots, copper[i], { money = i == 5 and "before" or "after" })
  end
  local l = lootLines(LZ)
  check("five lines", #l == 5, table.concat(l, "\n"))
  check("all copper", LZ.session.totals.money == 201 + 235 + 199 + 346 + 183, LZ.session.totals.money)
end)

W.test("a new window while the last one waits for its money", function()
  local LZ = begin()
  target(A)
  fire("PARTY_KILL", PLAYER, A)
  target(B)
  fire("PARTY_KILL", PLAYER, B)
  advance(1.5)
  W.lootWindow({ { guid = A } }, 100, { money = "never" })
  W.lootWindow({ { guid = B }, { guid = B, itemId = 4306, count = 1 } }, 50, { money = "before" })
  advance(3)
  local l = lootLines(LZ)
  check("two lines", #l == 2, table.concat(l, "\n"))
end)

W.test("/lz stop writes a window that still waits", function()
  local LZ = begin()
  target(A)
  fire("PARTY_KILL", PLAYER, A)
  advance(1.5)
  W.lootWindow({ { guid = A }, { guid = A, itemId = 4306, count = 1 } }, 100, { money = "never" })
  local session = LZ.session
  W.slash("stop")
  local n = 0
  for _, line in ipairs(session.log) do if line:sub(1, 2) == "L|" then n = n + 1 end end
  check("written", n == 1)
end)

W.test("an empty loot window writes nothing and does not wait", function()
  local LZ = begin()
  killAndLoot(A, {}, 0)
  check("no L line", #lootLines(LZ) == 0, table.concat(lootLines(LZ), "\n"))
  check("no loot in the chain", not kills(LZ)[1]:find("loot", 1, true), kills(LZ)[1])
end)

W.test("an empty window, then a window with coins", function()
  local LZ = begin()
  killAndLoot(A, {}, 0)
  killAndLoot(B, { { guid = B } }, 235)
  local l = lootLines(LZ)
  check("one L line with the copper", #l == 1 and l[1] == "L|0|mob|259267|36|2548|235||0|1", table.concat(l, "\n"))
end)

W.test("coins, then right away an empty window", function()
  local LZ = begin()
  killAndLoot(A, { { guid = A } }, 201)
  killAndLoot(B, {}, 0)
  local l = lootLines(LZ)
  check("one L line with the copper", #l == 1 and l[1] == "L|0|mob|259267|36|2548|201||0|1", table.concat(l, "\n"))
end)

-- Dungeons: unit GUIDs and names secret, no map for the player --------------------

local INMATE, PRISONER = 1708, 1706
local STOCKADE = { name = "The Stockade", id = 34 }

local function dungeonCorpse(extra)
  local info = { guid = W.secret("Creature-0-1-2-3-1708-SECRET"), name = W.secret("Defias Inmate"), level = 25,
    dead = true }
  for k, v in pairs(extra or {}) do info[k] = v end
  W.setUnit("target", info)
end

local function inDungeon()
  local LZ = begin()
  W.map, W.instance = nil, STOCKADE
  W.creatures[INMATE], W.creatures[PRISONER] = "Defias Inmate", "Defias Prisoner"
  return LZ
end

local function leaveDungeon()
  W.map, W.instance = 2548, nil
  fire("PLAYER_ENTERING_WORLD", false, false)
  advance(3)
end

W.test("dungeon: instance as zone, level from the target, name from the client once outside", function()
  local LZ = inDungeon()
  dungeonCorpse()
  W.lootWindow({ { guid = W.creature(INMATE, "AAAA"), itemId = 4306, count = 1 } })
  advance(1.5)
  check("name secret inside", LZ.npcName(INMATE) == nil and (LZ.db.npcNames.enUS or {})[INMATE] == nil)
  leaveDungeon()
  local l = lootLines(LZ)
  check("L line with level and instance", l[1] == "L|0|mob|1708|25|-34|0|4306:1|0|1", table.concat(l, "\n"))
  check("K line", kills(LZ)[1] == "K|0|1708|25|-34|loot|loot:0.0", kills(LZ)[1])
  check("zone", LZ.session.zones[-34] == "The Stockade", tostring(LZ.session.zones[-34]))
  check("name learned", LZ.db.npcNames.enUS[INMATE] == "Defias Inmate")
  local s = LZ.summarize(LZ.session)
  check("summary zones (started outside)", s.zones[1] == "Riverglades" and s.zones[2] == "The Stockade",
    table.concat(s.zones, ", "))
  check("summary mob", s.mobs[1].name == "Defias Inmate" and s.mobs[1].level == 25)
end)

W.test("dungeon: two corpses in one window get no level, names once outside", function()
  local LZ = inDungeon()
  dungeonCorpse()
  W.lootWindow({ { guid = W.creature(INMATE, "AAAA"), itemId = 4306, count = 1 },
    { guid = W.creature(PRISONER, "BBBB"), itemId = 2592, count = 1 } })
  advance(1.5)
  check("level unknown", lootLines(LZ)[1]:find("|0|-34|", 1, true) ~= nil, lootLines(LZ)[1])
  leaveDungeon()
  check("names", LZ.npcName(INMATE) == "Defias Inmate" and LZ.npcName(PRISONER) == "Defias Prisoner")
end)

W.test("names of older sessions are learned outside, not inside", function()
  local session = { started = 1, stopped = 601, activeSeconds = 600, character = "Testy", realm = "", level = 49,
    totals = { kinds = {} }, names = {}, zones = {}, log = { "L|4|mob|1707|0|0|334||0|1", "K|4|1707|0|0|loot|loot:0.0" },
    mobs = { ["1707:0"] = { npcId = 1707, level = 0, kills = 1, mob = 1 } } }
  local LZ = W.start({ locale = "enUS", sessions = { session } })
  W.creatures[1707] = "Defias Captive"
  W.instance = STOCKADE
  fire("ZONE_CHANGED_NEW_AREA")
  advance(3)
  check("not inside", (LZ.db.npcNames.enUS or {})[1707] == nil)
  W.instance = nil
  fire("ZONE_CHANGED_NEW_AREA")
  advance(3)
  check("outside", LZ.db.npcNames.enUS[1707] == "Defias Captive")
end)

W.test("dungeon: a living target is not used", function()
  local LZ = inDungeon()
  dungeonCorpse({ dead = false })
  W.lootWindow({ { guid = W.creature(INMATE, "BBBB"), itemId = 4306, count = 1 } })
  check("level unknown", lootLines(LZ)[1]:find("|1708|0|-34|", 1, true) ~= nil, lootLines(LZ)[1])
end)

W.test("open world: a dead target with a readable GUID of another mob is not used", function()
  local LZ = begin()
  W.setUnit("target", { guid = W.creature(PRISONER, "CCCC"), name = "Defias Prisoner", level = 26, dead = true })
  W.lootWindow({ { guid = W.creature(INMATE, "AAAA"), itemId = 4306, count = 1 } })
  advance(1.5)
  check("inmate has no name or level", LZ.npcName(INMATE) == nil
    and lootLines(LZ)[1]:find("|1708|0|2548|", 1, true) ~= nil, lootLines(LZ)[1])
  check("zone from the map", LZ.session.zones[2548] == "Riverglades" and LZ.session.zones[-34] == nil)
end)
