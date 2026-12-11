-- Core: SavedVariables, sessions, account-wide names.
local W = dofile(TEST_DIR .. "/wow.lua")
local check = W.check

W.test("new database", function()
  local LZ = W.start(nil)
  check("tables", type(LZ.db.sessions) == "table" and type(LZ.db.npcNames) == "table")
  check("locale and build", LZ.db.locale == "enUS" and LZ.db.build == "1.60.1.71346")
end)

W.test("the old name table without languages is dropped", function()
  local LZ = W.start({ locale = "enUS", sessions = {}, npcNames = { [42] = "Wolf" } })
  check("empty", next(LZ.db.npcNames) == nil)
  check("objects too", next(W.start({ objectNames = { [1735] = "Iron Deposit" } }).db.objectNames) == nil)
end)

W.test("diagnosis data of an earlier version is removed", function()
  local LZ = W.start({ locale = "enUS", sessions = {}, lootTrace = { "LOOT_READY" } })
  check("removed", LZ.db.lootTrace == nil)
end)

W.test("learned names stay", function()
  local LZ = W.start({ locale = "enUS", sessions = {}, npcNames = { enUS = { [42] = "Wolf" } } })
  check("kept", LZ.npcName(42) == "Wolf")
end)

W.test("names are kept per client language", function()
  W.locale = "deDE"
  local LZ = W.start({ locale = "enUS", sessions = {}, npcNames = { enUS = { [42] = "Wolf", [43] = "Bear" } } })
  check("English kept", LZ.db.npcNames.enUS[42] == "Wolf")
  check("English shown while no German name is known", LZ.npcName(42) == "Wolf")
  LZ.learnNpcName(42, "Wolf (de)")
  check("German name", LZ.npcName(42) == "Wolf (de)" and LZ.db.npcNames.enUS[42] == "Wolf")
  check("name lookup only in the client's language", LZ.npcIdOfName("Wolf (de)") == 42 and LZ.npcIdOfName("Bear") == nil)
  check("locale", LZ.db.locale == "deDE")
  W.locale = "enUS"
  check("English again", LZ.npcName(42) == "Wolf")
end)

W.test("start and stop a session", function()
  local LZ = W.start(nil)
  W.slash("start")
  check("running", LZ.session ~= nil and #LZ.db.sessions == 1)
  local session = LZ.session
  check("header", session.character == "Testy" and session.class == "DRUID" and session.faction == "Alliance")
  W.advance(90)
  W.slash("stop")
  check("stopped", LZ.session == nil and session.stopped ~= nil)
  check("active time", session.activeSeconds == 90, session.activeSeconds)
end)

W.test("a running session continues after /reload", function()
  local LZ = W.start(nil)
  W.slash("start")
  W.advance(30)
  local db = LZ.db
  LZ.session.activeSeconds = 30 -- written on logout in the client
  LZ = W.start(db)
  check("continues", LZ.session == db.sessions[1])
end)

W.test("errors in event handlers are caught, printed once and saved", function()
  local LZ = W.start(nil)
  LZ.on("LOOT_CLOSED", function() error("boom") end)
  W.fire("LOOT_CLOSED")
  W.fire("LOOT_CLOSED")
  local e = LZ.db.errors and LZ.db.errors[1]
  check("saved once, counted twice", e and #LZ.db.errors == 1 and e.where == "LOOT_CLOSED" and e.count == 2)
  check("message and stack", e and e.message:find("boom", 1, true) and type(e.stack) == "string")
  local printed = 0
  for _, line in ipairs(W.printed) do if line:find("Error in LOOT_CLOSED", 1, true) then printed = printed + 1 end end
  check("printed once", printed == 1, printed)
  W.slash("errors")
  check("/lz errors", W.printed[#W.printed]:find("LootalyzerDB.errors", 1, true))
  W.slash("errors clear")
  check("cleared", #LZ.db.errors == 0)
end)

W.test("errors in timers are caught too", function()
  local LZ = W.start(nil)
  C_Timer.After(1, LZ.protect("kill timer", function() error("late") end))
  W.advance(2)
  check("saved", LZ.db.errors and LZ.db.errors[1] and LZ.db.errors[1].where == "kill timer")
end)
