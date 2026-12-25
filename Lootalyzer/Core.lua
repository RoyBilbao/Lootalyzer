-- Lootalyzer: sessions, SavedVariables and the /lz command.
--
-- Everything is stored in LootalyzerDB (account-wide SavedVariables):
--   sessions[n]  one farming session (see newSession); the running one has no `stopped`
--   errors[n]    Lua errors caught in event handlers and timers (last 20; see LZ.call)
--   npcNames     names of every creature seen, by language: npcNames[locale][npcId]; names kills that
--                were reported by GUID only (see "Names" below)
--   objectNames  names of gathering nodes, chests and other objects, by language: objectNames[locale][id]
--   objectNamesUnsure  objectNamesUnsure[locale][id] = true: that name came from the mouse tooltip and
--                may belong to another object (see LZ.learnObjectName)
--   mini         the small window: shown, point, relativePoint, x, y
--   settings     options of the settings window: priceSource = best (default), auction, vendor;
--                language = enUS, deDE (nil = the game client's; see Locale.lua)
--
-- Events are stored as compact strings in session.log (one line each, read by the evaluation):
--   K|t|npcId|level|mapId|by|sources                   kill (level 0 = unknown, -1 = "??"); by = best report:
--                                                      self, pet (own killing blow), group, died, seen, xp,
--                                                      loot; sources = every report in order of arrival with
--                                                      seconds after the first, e.g. "self:0.0,xp:0.1,loot:4.8"
--                                                      (missing in older sessions)
--   X|t|kind|xp|id                                     experience: kind mob (id = npcId), quest (id = questId), other
--   Q|t|questId|xp|copper                              quest turned in (QUEST_TURNED_IN)
--   L|t|kind|sourceId|level|mapId|copper|itemId:count,...|again|own  one loot window (per source;
--                                                      own = 1: our/our group's kill, 0: someone else's;
--                                                      level only for creatures; sourceId = npcId, object
--                                                      id or, for kind item, the opened item's id; 0 =
--                                                      unknown, e.g. items opened in older sessions)
-- t       = seconds of active session time (logged-out time does not count)
-- kind    = mob, skin, mine, herb, fish, pickpocket, open, object, item, other
-- again   = 1 if this corpse/object was already looted before in this session
--
-- WoW writes the file to disk only on /reload or logout.

local ADDON_NAME, LZ = ...
local L = LZ.L

LZ.DB_VERSION = 1

local function print(...)
  _G.print("|cff7ec850Lootalyzer:|r", ...)
end
LZ.print = print

-- Errors ------------------------------------------------------------------------
--
-- The client hides Lua errors unless "scriptErrors" is on. Event handlers and timers therefore run
-- through LZ.call: an error is printed once per login and kept in LootalyzerDB.errors with its stack,
-- so it can be read after /reload (or with /lz errors).

local MAX_ERRORS = 20
local printedErrors = {}

local function recordError(where, err)
  local message = type(err) == "table" and tostring(err.message) or tostring(err)
  local stack = type(err) == "table" and err.stack or nil
  local db = LZ.db
  if db then
    db.errors = db.errors or {}
    local found
    for _, e in ipairs(db.errors) do
      if e.where == where and e.message == message then found = e end
    end
    if found then
      found.count, found.last = found.count + 1, time()
    else
      table.insert(db.errors, { where = where, message = message, stack = stack, count = 1, first = time(),
        last = time() })
      while #db.errors > MAX_ERRORS do table.remove(db.errors, 1) end
    end
  end
  local key = where .. message
  if not printedErrors[key] then
    printedErrors[key] = true
    print(L.ERROR_IN:format(where, message))
  end
end

local function catch(message)
  local stack
  if debugstack then
    stack = debugstack(2)
  elseif debug and debug.traceback then
    stack = debug.traceback("", 2)
  end
  return { message = message, stack = stack }
end

-- Calls f(...) and records an error instead of losing it.
function LZ.call(where, f, ...)
  local n, args = select("#", ...), { ... }
  local ok, err = xpcall(function() return f(unpack(args, 1, n)) end, catch)
  if not ok then recordError(where, err) end
end

-- f wrapped with LZ.call, e.g. for timers.
function LZ.protect(where, f)
  return function(...) return LZ.call(where, f, ...) end
end

-- Events ------------------------------------------------------------------------

-- WoW delivers events only to frames, so an invisible frame acts as receiver.
local frame = CreateFrame("Frame")
LZ.handlers = {}

-- Returns false if the client does not know the event.
function LZ.on(event, handler)
  local ok = pcall(frame.RegisterEvent, frame, event)
  if ok then LZ.handlers[event] = handler end
  return ok
end

function LZ.off(event)
  LZ.handlers[event] = nil
  pcall(frame.UnregisterEvent, frame, event)
end

frame:SetScript("OnEvent", function(_, event, ...)
  local handler = LZ.handlers[event]
  if handler then LZ.call(event, handler, ...) end
end)

-- Database ----------------------------------------------------------------------

-- true for a table of names by language: { [locale] = { [id] = name } }
local function byLocale(store)
  if type(store) ~= "table" then return false end
  for locale, names in pairs(store) do
    if type(locale) ~= "string" or type(names) ~= "table" then return false end
  end
  return true
end

-- Remembers a name in the client's language.
local function learnName(store, id, name)
  if type(id) ~= "number" or id <= 0 or type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then return end
  local locale = GetLocale()
  store[locale] = store[locale] or {}
  store[locale][id] = name
end

-- nil for values the client hands over as secret (issecretvalue), else the value
local function plain(value)
  if issecretvalue and issecretvalue(value) then return nil end
  return value
end

-- A name in the client's language if known, else in the language chosen in the settings, else in
-- another language that has it (alphabetical, so the choice is stable); nil if never seen.
local function knownName(store, id)
  if type(store) ~= "table" or not id then return nil end
  local own = store[GetLocale()]
  if own and own[id] then return own[id], GetLocale() end
  local chosen = store[LZ.language()]
  if chosen and chosen[id] then return chosen[id], LZ.language() end
  local locales = {}
  for locale, names in pairs(store) do
    if names[id] then locales[#locales + 1] = locale end
  end
  table.sort(locales)
  return locales[1] and store[locales[1]][id], locales[1]
end

local function initDatabase()
  local db = LootalyzerDB
  if type(db) ~= "table" then db = { version = LZ.DB_VERSION } end
  -- Future versions must migrate here instead of discarding recorded sessions.
  db.version = LZ.DB_VERSION
  db.sessions = db.sessions or {}
  db.lootTrace = nil -- diagnosis data of an earlier test version
  if type(db.settings) ~= "table" then db.settings = {} end
  if type(db.mini) ~= "table" then db.mini = {} end
  if not byLocale(db.npcNames) then db.npcNames = {} end -- also drops the old table without languages
  if not byLocale(db.objectNames) then db.objectNames = {} end
  if not byLocale(db.objectNamesUnsure) then db.objectNamesUnsure = {} end

  local version, build = GetBuildInfo()
  db.build = version .. "." .. build
  db.locale = GetLocale()

  LootalyzerDB = db
  LZ.db = db
end

-- Names -------------------------------------------------------------------------
--
-- Creature and object names come from the client, in its language, and are kept per language
-- (store[locale][id]): switching the client's language adds names instead of replacing them. A name
-- not known in the client's language is taken from another language that has it.

-- A creature's name as the client knows it, by npcId: the first line of the tooltip of a creature
-- link. Inside instances that text is secret, as are the names of units; outside it is readable, so
-- the names of creatures met in a dungeon are asked for once the player is outside again
-- (LZ.learnMissingNpcNames). nil if the client does not have the creature cached.
local function clientNpcName(npcId)
  if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end
  local ok, data = pcall(C_TooltipInfo.GetHyperlink, ("unit:Creature-0-0-0-0-%d-0000000000"):format(npcId))
  local line = ok and type(data) == "table" and type(data.lines) == "table" and data.lines[1]
  local name = type(line) == "table" and plain(line.leftText)
  if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT or name == UNKNOWN then return nil end
  return name
end

function LZ.learnNpcName(npcId, name) learnName(LZ.db.npcNames, npcId, name) end
function LZ.npcName(npcId) return knownName(LZ.db and LZ.db.npcNames, npcId) end
-- Object names are sure if they come with the gathering cast (its target) and unsure if they come from
-- the mouse tooltip (in dungeons the cast has no target name): the cursor may have been over another
-- object, e.g. when opening with the interact key. A sure name is never replaced by an unsure one; an
-- unsure name is replaced by any newer name, so a wrong one corrects itself.
function LZ.learnObjectName(objectId, name, unsure)
  local db = LZ.db
  local locale = GetLocale()
  local names, marks = db.objectNames[locale], db.objectNamesUnsure[locale]
  local known = names and names[objectId]
  if unsure and known and not (marks and marks[objectId]) then return end
  learnName(db.objectNames, objectId, name)
  if not (db.objectNames[locale] and db.objectNames[locale][objectId] == name) then return end -- not taken
  if unsure then
    db.objectNamesUnsure[locale] = marks or {}
    db.objectNamesUnsure[locale][objectId] = true
  elseif marks then
    marks[objectId] = nil
    if not next(marks) then db.objectNamesUnsure[locale] = nil end
  end
end

-- Name of an object (see knownName) and true if that name is unsure; nil if never seen.
function LZ.objectName(objectId)
  local db = LZ.db
  local name, locale = knownName(db and db.objectNames, objectId)
  if not name then return nil end
  local marks = db.objectNamesUnsure[locale]
  return name, (marks and marks[objectId]) == true
end

-- true inside a dungeon or other instance
local function inInstance()
  if IsInInstance then
    local inside = plain(IsInInstance())
    if inside ~= nil then return inside and true or false end
  end
  if GetInstanceInfo then
    local _, instanceType = GetInstanceInfo()
    instanceType = plain(instanceType)
    return instanceType ~= nil and instanceType ~= "none"
  end
  return false
end

-- Outside instances: asks the client for the names of all creatures of all sessions that have no name
-- in the client's language yet; returns how many were learned. The window shows them right away.
function LZ.learnMissingNpcNames()
  if not LZ.db or inInstance() then return 0 end
  local own = LZ.db.npcNames[GetLocale()] or {}
  local asked, learned = {}, 0
  for _, session in ipairs(LZ.db.sessions) do
    for _, mob in pairs(session.mobs or {}) do
      local npcId = type(mob) == "table" and mob.npcId
      if type(npcId) == "number" and npcId > 0 and not own[npcId] and not asked[npcId] then
        asked[npcId] = true
        local name = clientNpcName(npcId)
        if name then
          LZ.learnNpcName(npcId, name)
          own = LZ.db.npcNames[GetLocale()]
          learned = learned + 1
        end
      end
    end
  end
  if learned > 0 and LZ.namesLearned then LZ.namesLearned() end
  return learned
end

-- npcId of a creature name in the client's language (names from chat lines are in that language); nil
-- if not known
function LZ.npcIdOfName(name)
  local names = LZ.db and LZ.db.npcNames[GetLocale()]
  for npcId, known in pairs(names or {}) do
    if known == name then return npcId end
  end
end

-- Session time ------------------------------------------------------------------

local segmentStart -- GetTime() when the current part of the running session began

-- Active seconds of the running session.
function LZ.now()
  local session = LZ.session
  if not session then return 0 end
  return math.floor(session.activeSeconds + (GetTime() - segmentStart) + 0.5)
end

local function sessionSeconds(session)
  if session == LZ.session then return LZ.now() end
  return session.activeSeconds or 0
end
LZ.sessionSeconds = sessionSeconds

-- Instances (dungeons) have no map for the player: they get the negative instance id as map id and
-- the instance's name (GetInstanceInfo, else the zone text). nil if neither is known.
local function instanceMap()
  local name, instanceType, instanceId
  if GetInstanceInfo then
    local ok, n, t, _, _, _, _, _, id = pcall(GetInstanceInfo)
    if ok then name, instanceType, instanceId = plain(n), plain(t), plain(id) end
  end
  if instanceType == "none" then return nil end
  if (type(name) ~= "string" or name == "") and GetRealZoneText then name = plain(GetRealZoneText()) end
  if type(instanceId) ~= "number" or instanceId <= 0 or type(name) ~= "string" or name == "" then return nil end
  return -instanceId, name
end

-- Map id of the player's position (0 = unknown); the running session notes its name in zones.
local function currentMap()
  local mapId = C_Map and C_Map.GetBestMapForUnit and plain(C_Map.GetBestMapForUnit("player"))
  local name
  if type(mapId) ~= "number" then
    mapId, name = instanceMap()
    if not mapId then return 0 end
  end
  local session = LZ.session
  if session and not session.zones[mapId] then
    if not name then
      local info = C_Map.GetMapInfo and C_Map.GetMapInfo(mapId)
      name = info and plain(info.name)
    end
    session.zones[mapId] = name or true
  end
  return mapId
end
LZ.currentMap = currentMap

-- Counts every change of the running session's log (new or rewritten line); the window draws the
-- running session again only when it moved.
LZ.logVersion = 0

function LZ.logChanged()
  LZ.logVersion = LZ.logVersion + 1
end

function LZ.log(line)
  table.insert(LZ.session.log, line)
  LZ.logChanged()
end

-- Tells the window that a session was started, stopped or deleted.
local function sessionsChanged()
  if LZ.sessionsChanged then LZ.call("window", LZ.sessionsChanged) end
end

local function resume(session)
  LZ.session = session
  segmentStart = GetTime()
  LZ.startTracking()
end

local function newSession()
  return {
    started = time(),
    activeSeconds = 0,
    character = UnitName("player"),
    realm = GetRealmName(),
    class = select(2, UnitClass("player")),
    faction = UnitFactionGroup("player"),
    level = UnitLevel("player"),
    xp = UnitXP("player"),         -- XP into the current level at start
    xpMax = UnitXPMax("player"),   -- XP needed for the next level at start
    moneyStart = GetMoney(),
    totals = { kills = 0, loots = 0, money = 0, items = 0, xp = 0, kinds = {} },
    names = {}, -- npcId -> name
    mobs = {},  -- "npcId:level" -> { npcId, name, level, kills, mob, skin, ... } (see Tracker.lua)
    zones = {}, -- mapId -> name
    log = {},
  }
end

-- Running session of this character (survives /reload and logout).
local function findRunning()
  local name, realm = UnitName("player"), GetRealmName()
  for _, session in ipairs(LZ.db.sessions) do
    if not session.stopped and session.character == name and session.realm == realm then return session end
  end
end

-- Output ------------------------------------------------------------------------

local function money(copper)
  if GetCoinTextureString then return GetCoinTextureString(copper) end
  return ("%dg %ds %dc"):format(math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

local function duration(seconds)
  return ("%dh %02dm"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60)
end

-- "59 (45.2%)": level plus progress into it
local function levelText(level, xp, xpMax)
  if not level then return "?" end
  if not xp or not xpMax or xpMax <= 0 then return tostring(level) end
  return ("%d (%.1f%%)"):format(level, xp / xpMax * 100)
end

local function summary(session, index)
  local t = session.totals
  local state = session.stopped and "" or (" |cff5cc47a(%s)|r"):format(L.RUNNING)
  print(("#%d %s %s, %s%s"):format(index, date("%Y-%m-%d %H:%M", session.started), session.character,
    duration(sessionSeconds(session)), state))
  print(L.SUM_KILLS:format(t.kills, t.killsOwn or 0,
    t.loots, t.items, money(t.money)))
  local running = not session.stopped and session == LZ.session
  local levelNow = running and UnitLevel("player") or session.levelStop
  local xpNow = running and UnitXP("player") or session.xpStop
  local xpMaxNow = running and UnitXPMax("player") or session.xpMaxStop
  local seconds = sessionSeconds(session)
  local perHour = seconds > 0 and math.floor((t.xp or 0) * 3600 / seconds) or 0
  print(L.SUM_XP:format(t.xp or 0, perHour,
    levelText(session.level, session.xp, session.xpMax), levelText(levelNow, xpNow, xpMaxNow)))
  print(L.SUM_XP_FROM:format(t.xpMob or 0, t.xpQuest or 0, t.xpOther or 0))
  if (t.quests or 0) > 0 then
    print(L.SUM_QUESTS:format(t.quests, money(t.questMoney or 0)))
  end
  local kinds = {}
  for kind, count in pairs(t.kinds) do
    if kind ~= "mob" then kinds[#kinds + 1] = L["KIND_" .. kind:upper()] .. " " .. count end
  end
  if #kinds > 0 then print(L.SUM_GATHERING:format(table.concat(kinds, ", "))) end
end

local function indexOf(session)
  for i, s in ipairs(LZ.db.sessions) do
    if s == session then return i end
  end
end
LZ.indexOf = indexOf

-- Commands ----------------------------------------------------------------------

local function start()
  if LZ.session then
    print(L.ALREADY_RUNNING)
    return
  end
  local session = newSession()
  table.insert(LZ.db.sessions, session)
  resume(session)
  currentMap()
  print(L.STARTED:format(#LZ.db.sessions))
  sessionsChanged()
end
LZ.startSession = start

local function stop()
  local session = LZ.session
  if not session then
    print(L.NOT_RUNNING)
    return
  end
  session.activeSeconds = LZ.now()
  session.stopped = time()
  session.moneyStop = GetMoney()
  session.levelStop = UnitLevel("player")
  session.xpStop = UnitXP("player")
  session.xpMaxStop = UnitXPMax("player")
  LZ.stopTracking()
  LZ.session = nil
  summary(session, indexOf(session))
  print(L.STOPPED)
  sessionsChanged()
end
LZ.stopSession = stop

local function list()
  local sessions = LZ.db.sessions
  if #sessions == 0 then
    print(L.NO_SESSIONS_CHAT)
    return
  end
  for i = math.max(1, #sessions - 9), #sessions do summary(sessions[i], i) end
  if #sessions > 10 then print(L.OLDER_NOT_SHOWN:format(#sessions - 10)) end
end

-- Mobs of the running or last session by name + level: kills and loot windows per kind.
local function showMobs(argument)
  local sessions = LZ.db.sessions
  local index = tonumber(argument) or #sessions
  local session = sessions[index]
  if not session then
    print(L.USAGE_MOBS)
    return
  end
  local rows = {}
  for _, entry in pairs(session.mobs or {}) do rows[#rows + 1] = entry end
  table.sort(rows, function(a, b)
    local ka, kb = a.kills + (a.mob or 0) + (a.skin or 0), b.kills + (b.mob or 0) + (b.skin or 0)
    if ka ~= kb then return ka > kb end
    return (a.name or "") < (b.name or "")
  end)
  print(L.MOBS_OF:format(index, #rows))
  for _, entry in ipairs(rows) do
    local level = entry.level == -1 and "??" or (entry.level == 0 and "?" or tostring(entry.level))
    local parts = { L.MOBS_KILLS:format(entry.kills) }
    if entry.own then parts[#parts + 1] = L.MOBS_OWN:format(entry.own) end
    for _, kind in ipairs({ "mob", "skin", "pickpocket" }) do
      if entry[kind] then
        local text = ("%s %d"):format(kind == "mob" and L.MOBS_LOOTED or L["KIND_" .. kind:upper()], entry[kind])
        local foreign = entry[kind .. "Foreign"]
        if foreign then text = text .. L.MOBS_FOREIGN:format(foreign) end
        parts[#parts + 1] = text
      end
    end
    print(("  %s (%s): %s"):format(entry.name or L.NPC:format(entry.npcId), level, table.concat(parts, ", ")))
  end
end

-- Deletes a stopped session (the running one must be stopped first). Returns true if deleted.
function LZ.deleteSession(session)
  local index = session and indexOf(session)
  if not index then return false end
  if session == LZ.session then
    print(L.STOP_FIRST)
    return false
  end
  table.remove(LZ.db.sessions, index)
  print(L.DELETED:format(index))
  sessionsChanged()
  return true
end

local function delete(argument)
  local index = tonumber(argument)
  local session = index and LZ.db.sessions[index]
  if not session then
    print(L.USAGE_DELETE)
  else
    LZ.deleteSession(session)
  end
end

-- Caught Lua errors (newest last); "clear" removes them.
local function showErrors(argument)
  local errors = LZ.db.errors or {}
  if argument == "clear" then
    LZ.db.errors = {}
    print(L.ERRORS_CLEARED)
  elseif #errors == 0 then
    print(L.NO_ERRORS)
  else
    for i = math.max(1, #errors - 4), #errors do
      local e = errors[i]
      print(("%s %dx in %s: %s"):format(date("%Y-%m-%d %H:%M", e.last), e.count, e.where, e.message))
    end
    print(L.ERRORS_STACKS)
  end
end

-- Lists which APIs and events this client has (Forever mixes Classic and Retail APIs).
local function showApis()
  local checks = {
    "issecretvalue", "COMBATLOG_XPGAIN_FIRSTPERSON", "UnitIsTapDenied", "UnitIsDead", "C_Timer.NewTicker", "GetLootSourceInfo", "GetLootSlotLink", "GetLootSlotInfo", "IsFishingLoot",
    "GetSpellInfo", "C_Spell.GetSpellName", "C_Map.GetBestMapForUnit", "GetCoinTextureString", "C_Timer.After", "UnitTokenFromGUID",
    "GetItemInfo", "C_Item.GetItemInfo", "GetItemInfoInstant", "BackdropTemplateMixin", "UISpecialFrames", "Minimap",
    "C_Item.GetItemGUID", "C_Item.GetItemID", "C_Item.DoesItemExist", "ItemLocation.CreateFromBagAndSlot",
    "C_Container.GetContainerNumSlots", "C_Container.GetContainerItemID", "C_Container.UseContainerItem",
    "UseContainerItem", "hooksecurefunc", "GameTooltipTextLeft1", "GetInstanceInfo", "GetRealZoneText",
    "C_TooltipInfo.GetHyperlink",
  }
  for _, path in ipairs(checks) do
    local value = _G
    for part in path:gmatch("[^.]+") do value = type(value) == "table" and value[part] or nil end
    print(path, value and "|cff5cc47ayes|r" or "|cfff07a70no|r")
  end
  local probe = CreateFrame("Frame")
  for _, event in ipairs({ "LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_CLOSED", "QUEST_TURNED_IN", "NAME_PLATE_UNIT_ADDED",
    "PARTY_KILL", "UNIT_DIED", "CHAT_MSG_COMBAT_XP_GAIN", "UNIT_SPELLCAST_SENT" }) do
    local ok = pcall(probe.RegisterEvent, probe, event)
    print("event " .. event, ok and "|cff5cc47ayes|r" or "|cfff07a70no|r")
  end
  probe:UnregisterAllEvents()
end

SLASH_LOOTALYZER1 = "/lz"
SLASH_LOOTALYZER2 = "/lootalyzer"
SlashCmdList.LOOTALYZER = function(msg)
  local command, argument = strtrim(msg or ""):lower():match("^(%S*)%s*(.-)$")
  if command == "start" then
    start()
  elseif command == "stop" then
    stop()
  elseif command == "list" then
    list()
  elseif command == "mobs" then
    showMobs(argument)
  elseif command == "delete" then
    delete(argument)
  elseif command == "apis" then
    showApis()
  elseif command == "show" then
    LZ.toggleWindow()
  elseif command == "errors" then
    showErrors(argument)
  elseif command == "settings" or command == "options" or command == "config" then
    LZ.toggleSettings()
  else
    if LZ.session then
      summary(LZ.session, indexOf(LZ.session))
    else
      print(L.NO_SESSION_RUNNING_CHAT)
    end
    print(L.COMMANDS)
  end
end

-- Lifecycle ---------------------------------------------------------------------

-- Names the function the client blocked (instead of only Blizzard's generic popup).
local function reportBlocked(addon, func)
  if addon == ADDON_NAME then print(L.BLOCKED, tostring(func)) end
end
LZ.on("ADDON_ACTION_BLOCKED", reportBlocked)
LZ.on("ADDON_ACTION_FORBIDDEN", reportBlocked)

LZ.on("ADDON_LOADED", function(name)
  if name ~= ADDON_NAME then return end
  initDatabase()
end)

-- A session started before /reload or logout continues automatically.
LZ.on("PLAYER_LOGIN", function()
  local session = findRunning()
  if session then
    resume(session)
    print(L.CONTINUES:format(indexOf(session)))
  end
end)

-- Names of creatures met in a dungeon: asked for once the player is outside (a short pause lets the
-- client settle after the loading screen).
local NAMES_DELAY = 3
local function learnNamesSoon()
  if C_Timer and C_Timer.After then
    C_Timer.After(NAMES_DELAY, LZ.protect("npc names", LZ.learnMissingNpcNames))
  end
end
LZ.on("PLAYER_ENTERING_WORLD", learnNamesSoon)
LZ.on("ZONE_CHANGED_NEW_AREA", learnNamesSoon)

-- Fires on /reload and logout, before SavedVariables are written.
LZ.on("PLAYER_LOGOUT", function()
  if LZ.session then LZ.session.activeSeconds = LZ.now() end
end)
