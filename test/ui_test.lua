-- Window: minimap button, list of sessions, detail page with ◀ ▶, drops, items loaded later.
local W = dofile(TEST_DIR .. "/wow.lua")
local F = dofile(TEST_DIR .. "/fixtures.lua")
local check = W.check

W.loading[9999] = { name = "Mystery Item", quality = 2, sellPrice = 1000, icon = 134400 }

-- sessions: #1 small (older), #2 the farm session, #3 small
local function open()
  local LZ = W.start({ locale = "enUS", sessions = {
    F.smallSession(1796600000), F.farmSession(), F.smallSession(1796800000) } })
  LootalyzerMinimapButton:Click()
  return LZ
end

-- visible row whose first cell (plain) is exactly the text
local function row(text)
  for _, r in ipairs(W.rowsWith(text)) do
    if W.plain(r.cells[1].text):gsub("^[%+%-]? *", "") == text then return r end
  end
end

local function cells(r)
  local out = {}
  for i, cell in ipairs(r.cells) do out[i] = cell.shown and W.plain(cell.text or "") or "" end
  return out
end

W.test("minimap button opens and closes the window", function()
  W.start({ locale = "enUS", sessions = {} })
  check("button", LootalyzerMinimapButton ~= nil)
  LootalyzerMinimapButton:Click()
  check("open", LootalyzerFrame and LootalyzerFrame:IsShown())
  check("empty list", W.shows("No sessions recorded yet"))
  LootalyzerMinimapButton:Click()
  check("closed", not LootalyzerFrame:IsShown())
end)

W.test("/lz show, ESC and the close button", function()
  W.start({ locale = "enUS", sessions = {} })
  W.slash("show")
  check("open", LootalyzerFrame:IsShown())
  local found = false
  for _, name in ipairs(UISpecialFrames) do found = found or name == "LootalyzerFrame" end
  check("ESC closes it (UISpecialFrames)", found)
  W.slash("show")
  check("toggled", not LootalyzerFrame:IsShown())
end)

W.test("list: newest first, values", function()
  open()
  check("header", W.shows("Total value") and W.shows("XP/h"))
  local r3, r2 = row("3"), row("2")
  check("three rows", r3 and r2 and row("1"))
  check("order", r3 and r2 and r3.point[5] > r2.point[5]) -- y offsets: row 3 above row 2
  local c = cells(r2)
  check("farm session", c[3] == "Testy" and c[4] == "Riverglades" and c[5] == "1h 00m" and c[6] == "31s 22c"
    and c[7] == "31s 22c" and c[8] == "811", table.concat(c, " | "))
end)

W.test("list: running session on top", function()
  local LZ = W.start({ locale = "enUS", sessions = { F.farmSession() } })
  W.slash("start")
  W.advance(60)
  W.slash("show")
  local r1, r2 = row("1"), row("2")
  check("running marked", r2 and cells(r2)[2]:find("(running)", 1, true))
  check("on top", r1 and r2 and r2.point[5] > r1.point[5])
  check("running not changed by opening", LZ.session ~= nil)
end)

W.test("detail page: title, tiles, sections", function()
  open()
  row("2"):Click()
  check("title", W.shows("#2") and W.shows("Riverglades") and W.shows("1h 00m active"))
  check("tiles", W.shows("31s 22c") and W.shows("10s 67c") and W.shows("+ 20s quests") and W.shows("811"))
  check("mob rows", row("Plains Coyote (36)") and row("Plains Coyote (37)") and row("Freshwater Crocolisk (30)"))
  local c = cells(row("Plains Coyote (37)"))
  check("mob columns", c[2] == "2" and c[3] == "1" and c[4] == "1" and c[6] == "75" and c[8] == "1s 32c",
    table.concat(c, " | "))
  check("object by id", row("Mining: Object 1735") ~= nil)
  check("item names", row("Silk Cloth") ~= nil and row("Item 9999") ~= nil)
  check("notes", W.shows("1 items are still loading") and W.shows("1 items have no price"))
  check("kill reports", W.shows("Kills by best report: self 2, died 1"))
end)

W.test("detail page: opened containers from the loot", function()
  W.items[5524] = { name = "Thick-shelled Clam", quality = 1, sellPrice = 100, icon = 134432 }
  local session = F.smallSession(1796700000)
  session.log = { "L|5|fish|35591|0|2548|0|5524:2|0|0", "L|9|item|5524|0|2548|0|4306:1|0|0" }
  W.start({ locale = "enUS", sessions = { session } })
  W.slash("show")
  row("1"):Click()
  check("count with opened", cells(row("Thick-shelled Clam"))[2] == "2 (1 opened)",
    table.concat(cells(row("Thick-shelled Clam")), " | "))
  check("note", W.shows("1 looted containers were opened"))
end)

W.test("clicking a mob shows its drops", function()
  open()
  row("2"):Click()
  check("closed: silk once (items)", #W.rowsWith("Silk Cloth") == 1)
  row("Plains Coyote (36)"):Click()
  check("open: silk also as drop", #W.rowsWith("Silk Cloth") == 2)
  local drop
  for _, r in ipairs(W.rowsWith("Silk Cloth")) do
    if cells(r)[4] == "50%" then drop = r end
  end
  check("drop rate", drop ~= nil)
  row("Plains Coyote (36)"):Click()
  check("closed again", #W.rowsWith("Silk Cloth") == 1)
end)

W.test("previous and next session", function()
  local LZ = open()
  row("1"):Click()
  check("first: no previous", not LootalyzerFrame.prevButton:IsEnabled() and LootalyzerFrame.nextButton:IsEnabled())
  LootalyzerFrame.nextButton:Click()
  check("second", W.shows("#2") and row("Freshwater Crocolisk (30)") ~= nil)
  LootalyzerFrame.nextButton:Click()
  check("last: no next", W.shows("#3") and not LootalyzerFrame.nextButton:IsEnabled())
  LootalyzerFrame.prevButton:Click()
  check("back to second", W.shows("#2"))
  LootalyzerFrame.backButton:Click()
  check("list again", W.shows("Total value") and not W.shows("Kills by best report"))
  check("state", LZ ~= nil)
end)

W.test("items loaded later fill in", function()
  open()
  row("2"):Click()
  check("loading", row("Item 9999") ~= nil)
  W.itemArrives(9999)
  W.advance(0.5)
  check("name", row("Mystery Item") ~= nil and row("Item 9999") == nil)
  check("value", W.shows("41s 22c"))
end)

W.test("the window remembers where it was moved", function()
  local LZ = open()
  LootalyzerFrame.point = { "TOPLEFT", UIParent, "TOPLEFT", 120, -80 }
  LootalyzerFrame.scripts.OnDragStop(LootalyzerFrame)
  check("saved", LZ.db.window and LZ.db.window.x == 120 and LZ.db.window.y == -80)
end)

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

W.test("start and stop from the window", function()
  local LZ = W.start({ locale = "enUS", sessions = { F.farmSession() } })
  W.slash("show")
  local button = LootalyzerFrame.sessionButton
  check("start button", button:GetText() == "Start session")
  check("no session", W.shows("No session running"))
  button:Click()
  check("running", LZ.session ~= nil and #LZ.db.sessions == 2)
  check("stop button", button:GetText() == "Stop session")
  check("detail of the new session", W.shows("#2  ") and W.shows("(running)"))
  check("status", W.shows("#2 running"))
  W.advance(65)
  check("clock", W.shows("0:01:05"))
  button:Click()
  check("stopped", LZ.session == nil and LZ.db.sessions[2].stopped ~= nil)
  check("start button again", button:GetText() == "Start session" and W.shows("No session running"))
  check("final result shown", W.shows("#2  ") and not W.shows("(running)"))
end)

W.test("/lz start and stop update the open window", function()
  W.start({ locale = "enUS", sessions = { F.farmSession() } })
  W.slash("show")
  W.slash("start")
  check("stop button", LootalyzerFrame.sessionButton:GetText() == "Stop session")
  check("running row", row("2") and cells(row("2"))[2]:find("(running)", 1, true))
  W.slash("stop")
  check("start button", LootalyzerFrame.sessionButton:GetText() == "Start session")
  check("row stopped", row("2") and not cells(row("2"))[2]:find("(running)", 1, true))
end)

W.test("the status line opens the running session", function()
  W.start({ locale = "enUS", sessions = { F.farmSession() } })
  W.slash("start")
  W.slash("show")
  check("list", W.shows("Total value"))
  LootalyzerFrame.status:Click()
  check("detail of the running session", W.shows("#2  ") and W.shows("(running)"))
end)

W.test("the running session's page follows new log lines", function()
  local LZ = W.start({ locale = "enUS", sessions = {} })
  W.slash("start")
  W.slash("show")
  LZ.showDetail(1)
  local calls = countSummaries(LZ, function() W.advance(5) end)
  check("no evaluation without new lines", calls == 0, calls)
  check("clock moves", W.shows("0:00:05"))
  calls = countSummaries(LZ, function()
    LZ.log("K|3|259267|36|2548|self|self:0.0")
    check("not drawn at once", row("NPC 259267 (36)") == nil)
    W.advance(1)
  end)
  check("drawn within a second", row("NPC 259267 (36)") ~= nil)
  check("evaluated once", calls == 1, calls)
end)

W.test("list: only the running row moves on", function()
  local LZ = W.start({ locale = "enUS", sessions = { F.farmSession() } })
  W.slash("start")
  W.slash("show")
  local before = cells(row("1"))[6]
  local calls = countSummaries(LZ, function() W.advance(120) end)
  check("time", cells(row("2"))[5] == "0h 02m", cells(row("2"))[5])
  check("no evaluation without new lines", calls == 0, calls)
  calls = countSummaries(LZ, function()
    LZ.log("L|5|mob|259267|36|2548|250|4306:1|0|1") -- 250c + silk (vendor 150)
    W.advance(1)
  end)
  check("value", cells(row("2"))[6] == "4s", cells(row("2"))[6])
  check("only the running session evaluated", calls == 1, calls)
  check("other row unchanged", cells(row("1"))[6] == before)
end)

W.test("a closed window does not work", function()
  local LZ = W.start({ locale = "enUS", sessions = {} })
  W.slash("start")
  W.slash("show")
  W.slash("show")
  local calls = countSummaries(LZ, function()
    LZ.log("K|3|259267|36|2548|self|self:0.0")
    W.advance(10)
  end)
  check("closed", not LootalyzerFrame:IsShown())
  check("no evaluation", calls == 0, calls)
end)

W.test("delete a session from its page, after asking", function()
  local LZ = open()
  local farm = LZ.db.sessions[2]
  row("2"):Click()
  LootalyzerFrame.deleteButton:Click()
  check("asks", W.popup and W.popup.text:find("Delete session #2 ", 1, true) ~= nil, W.popup and W.popup.text)
  check("nothing deleted yet", #LZ.db.sessions == 3)
  W.answerPopup(false)
  check("cancel keeps it", #LZ.db.sessions == 3 and LZ.db.sessions[2] == farm)
  LootalyzerFrame.deleteButton:Click()
  W.answerPopup(true)
  check("deleted", #LZ.db.sessions == 2 and LZ.db.sessions[2] ~= farm)
  check("chat", W.printed[#W.printed]:find("Session #2 deleted.", 1, true) ~= nil)
  check("back to the list", W.shows("Total value") and row("3") == nil)
end)

W.test("the running session cannot be deleted", function()
  local LZ = W.start({ locale = "enUS", sessions = { F.farmSession() } })
  W.slash("start")
  W.slash("show")
  LZ.showDetail(2)
  check("button disabled", not LootalyzerFrame.deleteButton:IsEnabled())
  LootalyzerFrame.deleteButton.scripts.OnEnter(LootalyzerFrame.deleteButton)
  check("tooltip says why", W.plain(table.concat(GameTooltip.lines, " ")):find("Stop the session", 1, true) ~= nil)
  LZ.showDetail(1)
  check("a stopped one can", LootalyzerFrame.deleteButton:IsEnabled())
end)

W.test("the page keeps its session when an older one is deleted", function()
  local LZ = open()
  local newest = LZ.db.sessions[3]
  LZ.showDetail(3)
  W.slash("delete 1")
  check("deleted", #LZ.db.sessions == 2 and LZ.db.sessions[2] == newest)
  check("same session, new number", W.shows("#2  ") and not W.shows("#3  "))
  check("no next", not LootalyzerFrame.nextButton:IsEnabled())
end)
