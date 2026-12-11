-- Small window: opened by the arrow of the large window, clock and values of the running session,
-- start/stop, back to the large window, kept open across /reload.
local W = dofile(TEST_DIR .. "/wow.lua")
local F = dofile(TEST_DIR .. "/fixtures.lua")
local check = W.check

local function shows(text) return W.shows(text, LootalyzerMiniFrame) end

-- counts evaluations (LZ.summarize) while f runs
local function countSummaries(LZ, f)
  local calls, summarize = 0, LZ.summarize
  LZ.summarize = function(...)
    calls = calls + 1
    return summarize(...)
  end
  f()
  LZ.summarize = summarize
  return calls
end

local function runningInLargeWindow()
  local LZ = W.start({ locale = "enUS", sessions = { F.farmSession() } })
  W.slash("start")
  W.slash("show")
  return LZ
end

W.test("the arrow of the large window opens the small one", function()
  local LZ = runningInLargeWindow()
  LootalyzerFrame.shrinkButton:Click()
  check("large closed", not LootalyzerFrame:IsShown())
  check("small open", LootalyzerMiniFrame and LootalyzerMiniFrame:IsShown())
  check("remembered", LZ.db.mini.shown == true)
  check("running session", shows("#2 running") and shows("0:00:00"))
  check("stop button", LootalyzerMiniFrame.button:GetText() == "Stop session")
end)

W.test("clock every second, evaluation only after new log lines", function()
  local LZ = runningInLargeWindow()
  LootalyzerFrame.shrinkButton:Click()
  local calls = countSummaries(LZ, function() W.advance(65) end)
  check("clock", shows("0:01:05"))
  check("no evaluation", calls == 0, calls)
  calls = countSummaries(LZ, function()
    LZ.log("K|70|259267|36|2548|self|self:0.0")
    LZ.log("L|72|mob|259267|36|2548|250|4306:1|0|1") -- 250c + silk (vendor 150)
    W.advance(1)
  end)
  check("evaluated once", calls == 1, calls)
  check("values", shows("4s") and shows("1 kills"))
end)

W.test("stop and start in the small window", function()
  local LZ = runningInLargeWindow()
  LootalyzerFrame.shrinkButton:Click()
  LootalyzerMiniFrame.button:Click()
  check("stopped", LZ.session == nil and LZ.db.sessions[2].stopped ~= nil)
  check("no session", shows("No session running") and LootalyzerMiniFrame.button:GetText() == "Start session")
  LootalyzerMiniFrame.button:Click()
  check("started", LZ.session ~= nil and #LZ.db.sessions == 3 and shows("#3 running"))
end)

W.test("the arrow of the small window opens the running session in the large one", function()
  local LZ = runningInLargeWindow()
  LZ.showList()
  LootalyzerFrame.shrinkButton:Click()
  LootalyzerMiniFrame.enlargeButton:Click()
  check("small closed", not LootalyzerMiniFrame:IsShown() and LZ.db.mini.shown == false)
  check("large open", LootalyzerFrame:IsShown())
  check("on the running session", W.shows("#2  ") and W.shows("(running)") and not W.shows("Total value"))
end)

W.test("/lz start and stop update the open small window", function()
  W.start({ locale = "enUS", sessions = {} })
  W.slash("show")
  LootalyzerFrame.shrinkButton:Click()
  check("no session", shows("No session running"))
  W.slash("start")
  check("running", shows("#1 running"))
  W.slash("stop")
  check("stopped", shows("No session running"))
end)

W.test("close, and back after /reload where it was", function()
  local LZ = runningInLargeWindow()
  LootalyzerFrame.shrinkButton:Click()
  LootalyzerMiniFrame.point = { "TOPLEFT", UIParent, "TOPLEFT", 300, -40 }
  LootalyzerMiniFrame.scripts.OnDragStop(LootalyzerMiniFrame)
  check("position", LZ.db.mini.x == 300 and LZ.db.mini.y == -40)
  local db = LZ.db
  LZ = W.start(db) -- /reload: the session continues, the small window comes back
  check("open again", LootalyzerMiniFrame and LootalyzerMiniFrame:IsShown() and shows("#2 running"))
  check("same place", LootalyzerMiniFrame.point[4] == 300 and LootalyzerMiniFrame.point[5] == -40)
  LootalyzerMiniFrame.closeButton:Click()
  check("closed", not LootalyzerMiniFrame:IsShown() and LZ.db.mini.shown == false)
  W.start(LZ.db)
  check("stays closed", LootalyzerMiniFrame == nil or not LootalyzerMiniFrame:IsShown())
end)

W.test("German", function()
  W.locale = "deDE"
  W.start({ locale = "deDE", sessions = { F.farmSession() } })
  W.slash("start")
  W.slash("show")
  LootalyzerFrame.shrinkButton:Click()
  check("texts", shows("#2 läuft") and shows("Kills") and shows("EP/h"))
  check("button", LootalyzerMiniFrame.button:GetText() == "Session beenden")
  W.locale = "enUS"
end)
