-- Records kills and loot while a session is running (events are registered only then).
--
-- No combat log: WoW Forever (like the Midnight client) blocks COMBAT_LOG_EVENT_UNFILTERED for
-- addons. Kills come from several reports instead:
--   PARTY_KILL (attacker, target)  the player, pet or a group member landed the killing blow
--   UNIT_DIED (guid)               a creature died; counted if the player/group was fighting it
--   CHAT_MSG_COMBAT_XP_GAIN        "<mob> dies, you gain N experience." (name + exact kill XP)
--   unit scan                      target, mouseover, focus, nameplates: in combat and tapped by
--                                  the player/group (not UnitIsTapDenied), then dead
--   loot rights                    looting a corpse that was not counted yet
-- One death reported several times stays one kill (by GUID, or by name within 3 s). The K line is
-- written 1 s after the first report, with the best "by" any report gave:
--   self, pet (own killing blow), group, died, seen, xp, loot
-- and the chain of all reports (each kind once, delay after the first), e.g. "self:0.0,xp:0.1".
--
-- Loot:   LOOT_READY/LOOT_OPENED reads all slots and their source (GetLootSourceInfo); only slots that
--         are actually taken (LOOT_SLOT_CLEARED) are logged. Copper = GetMoney() difference from opening
--         the window until the money is credited, which happens only after LOOT_CLOSED (PLAYER_MONEY);
--         see onLootClosed. For creatures, own = 1 if the corpse was our (or our group's) kill, 0 if
--         someone else killed it (e.g. skinning foreign kills).
-- Kind:   gathering casts (UNIT_SPELLCAST_SUCCEEDED, matched by spell name so all ranks count) right
--         before the loot window decide skin/mine/herb/...; IsFishingLoot() marks fishing.
-- Source: creatures and objects carry their id in the GUID. Items opened from the bags (clams,
--         lockboxes) do not: their id is found by looking for the item with the loot source's GUID in
--         the bags, or else taken from the item used from the bags right before.
-- Names:  object names are learned in the client's language (LZ.learnObjectName): the target name of
--         the gathering cast (UNIT_SPELLCAST_SENT), else the world tooltip when the cast starts, else
--         the world tooltip shown right before the loot window (no cast). Names from a tooltip are
--         unsure (the cursor may have been over another object).
-- Values the client hands over as secret (issecretvalue) are ignored.

local _, LZ = ...

local GATHER_SPELLS = {
  [2575] = "mine",       -- Mining
  [2366] = "herb",       -- Herb Gathering
  [8613] = "skin",       -- Skinning
  [921] = "pickpocket",  -- Pick Pocket
  [3365] = "open",       -- Opening (chests, lockboxes on the ground)
}
local GATHER_WINDOW = 3   -- seconds between cast and loot window
local HOVER_WINDOW = 3    -- seconds between a world tooltip (object name) and the loot window
local USE_WINDOW = 3      -- seconds between using a bag item and its loot window
local MERGE_WINDOW = 3    -- seconds: reports by name belong to a kill this recent
local KILL_DELAY = 1      -- seconds until a kill is written (other reports may still come)
local QUEST_XP_WAIT = 5   -- seconds a turned-in quest waits for its XP update
local CHAT_XP_WAIT = 3    -- seconds an XP chat line waits for its XP update
local MONEY_WAIT = 2      -- seconds a closed loot window waits for its money (see onLootClosed)
local BY_RANK = { self = 7, pet = 6, group = 5, died = 4, seen = 3, xp = 2, loot = 1 }

local gatherKindByName -- spell name -> kind, built on first start (needs spell data)
local xpPattern        -- Lua pattern of COMBATLOG_XPGAIN_FIRSTPERSON
local playerGUID, petGUID
local engaged = {}       -- creature GUIDs the player/group was fighting
local killed = {}        -- creature GUID -> kill record
local recentKills = {}   -- kill records of the last seconds (for reports by name)
local looted = {}        -- kind .. source GUID already looted this session
local lastGather         -- { kind, at, target }: last gathering cast (target = object name)
local castTarget         -- { kind, name }: target name of the gathering cast being sent
local lastHover          -- { name, at }: last world tooltip (an object under the cursor)
local lastUsedItem       -- { itemId, at }: last item used from the bags
local loot               -- current loot window
local waiting            -- closed loot window waiting for its money (see onLootClosed)
local finishWaiting      -- function, defined with onLootClosed
local lastXP, lastXPMax  -- XP baseline for PLAYER_XP_UPDATE
local lastKill           -- last kill record (XP fallback without chat lines)
local pendingQuests = {} -- { questId, xp, at } turned in, XP not yet matched
local chatXP = {}        -- { kill, amount, at } from XP chat lines, not yet matched
local chatXPWorks        -- an XP chat line was seen this session
local seen = {}          -- creature GUID -> { name, level } from target, mouseover, nameplates

local function plain(value)
  if issecretvalue and issecretvalue(value) then return nil end
  return value
end

local function spellName(spellId)
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellId) end
  if GetSpellInfo then return (GetSpellInfo(spellId)) end
end

local function buildGatherNames()
  gatherKindByName = {}
  for spellId, kind in pairs(GATHER_SPELLS) do
    local name = spellName(spellId)
    if name then gatherKindByName[name] = kind end
  end
end

-- "%s dies, you gain %d experience." -> pattern with captures in argument order
-- (some locales write %2$d before %1$s).
local function makePattern(format)
  if type(format) ~= "string" or format == "" then return nil end
  local out, order, i = {}, {}, 1
  while i <= #format do
    local c = format:sub(i, i)
    if c == "%" then
      local position, conversion = format:match("^%%(%d)%$([sd])", i)
      local skip = 4
      if not conversion then
        conversion = format:match("^%%([sd])", i)
        skip = 2
      end
      if conversion then
        order[#order + 1] = tonumber(position) or (#order + 1)
        out[#out + 1] = conversion == "d" and "([%d%.,]+)" or "(.-)"
        i = i + skip
      else
        out[#out + 1] = "%%"
        i = i + (format:sub(i + 1, i + 1) == "%" and 2 or 1)
      end
    elseif c:find("[%(%)%.%+%-%*%?%[%]%^%$]") then
      out[#out + 1] = "%" .. c
      i = i + 1
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
  return { pattern = "^" .. table.concat(out), order = order }
end

local function match(p, text)
  if not p or type(text) ~= "string" then return nil end
  local captures = { text:match(p.pattern) }
  if #captures == 0 then return nil end
  local args = {}
  for k, argument in ipairs(p.order) do args[argument] = captures[k] end
  return args
end

-- "Creature-0-server-instance-zone-npcId-spawn" -> "Creature", npcId
local function parseGUID(guid)
  guid = plain(guid)
  if type(guid) ~= "string" then return nil end
  local unitType, _, _, _, _, id = strsplit("-", guid)
  return unitType, tonumber(id)
end

local function isCreature(guid)
  guid = plain(guid)
  return type(guid) == "string" and (guid:sub(1, 9) == "Creature-" or guid:sub(1, 8) == "Vehicle-")
end

local function isItem(guid)
  guid = plain(guid)
  return type(guid) == "string" and guid:sub(1, 5) == "Item-"
end

-- Item id of the bag item with this GUID; nil if the client cannot tell.
local function bagItemId(guid)
  if not (C_Item and C_Item.GetItemGUID and C_Item.GetItemID and ItemLocation and ItemLocation.CreateFromBagAndSlot) then
    return nil
  end
  local numSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  if not numSlots then return nil end
  for bag = 0, NUM_BAG_SLOTS or 4 do
    for slot = 1, numSlots(bag) or 0 do
      local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
      if (not C_Item.DoesItemExist or C_Item.DoesItemExist(location)) and C_Item.GetItemGUID(location) == guid then
        return C_Item.GetItemID(location)
      end
    end
  end
end

-- Item id of an opened bag item (clam, lockbox): by its GUID, else the item used right before.
local function openedItemId(guid)
  local ok, itemId = pcall(bagItemId, guid)
  itemId = ok and plain(itemId) or nil
  if type(itemId) == "number" then return itemId end
  if lastUsedItem and GetTime() - lastUsedItem.at <= USE_WINDOW then return lastUsedItem.itemId end
end

-- Mob name and level -----------------------------------------------------------
--
-- No event names a mob's level, so name and level come from unit tokens: remembered whenever a
-- creature is targeted, moused over or gets a nameplate, and looked up again at kill/loot time.
-- Level 0 = unknown, -1 = "??" (far above the player).
-- In dungeons unit GUIDs and names are secret, but the loot source's GUID is not: a loot window with
-- a single corpse takes the level from the dead creature on target or mouseover whose GUID is secret
-- (see rememberCorpse). Names are asked for outside the dungeon (LZ.learnMissingNpcNames).
-- Names are also learned account-wide (LootalyzerDB.npcNames): a kill reported by GUID only still
-- gets its name, so the XP chat line (name only) finds it.

local function learnName(npcId, name) LZ.learnNpcName(npcId, name) end
local function knownName(npcId) return LZ.npcName(npcId) end

local UNIT_TOKENS = { "target", "mouseover", "focus", "pettarget", "targettarget" }

local function remember(unit)
  local guid = plain(UnitGUID(unit))
  if not isCreature(guid) then return end
  local level = plain(UnitLevel(unit))
  if not level or level == 0 then return end -- data not ready yet
  local name = plain(UnitName(unit))
  seen[guid] = { name = name, level = level }
  local _, npcId = parseGUID(guid)
  learnName(npcId, name)
end

-- The one corpse of a loot window, by its (plain) loot source GUID: the level of a dead creature on
-- target or mouseover whose own GUID is secret. Not used with several corpses (which unit belongs to
-- which is unknown).
local function rememberCorpse(window)
  local corpse
  for _, info in pairs(window.slots) do
    if isCreature(info.guid) then
      if corpse and corpse ~= info.guid then return end
      corpse = info.guid
    end
  end
  if not corpse or seen[corpse] then return end
  for _, unit in ipairs({ "target", "mouseover" }) do
    local guid = UnitGUID(unit)
    if guid ~= nil and plain(guid) == nil and plain(UnitIsDead(unit)) == true
      and not plain(UnitIsPlayer and UnitIsPlayer(unit)) then
      local level = plain(UnitLevel(unit))
      if type(level) == "number" and level ~= 0 then
        seen[corpse] = { level = level }
        return
      end
    end
  end
end

local function mobInfo(guid, fallbackName)
  if guid and not seen[guid] then
    local token = UnitTokenFromGUID and plain(UnitTokenFromGUID(guid))
    if token then remember(token) end
    for _, unit in ipairs(UNIT_TOKENS) do
      if not seen[guid] and plain(UnitGUID(unit)) == guid then remember(unit) end
    end
  end
  local info = guid and seen[guid]
  local name = (info and info.name) or fallbackName
  if not name and guid then name = knownName(select(2, parseGUID(guid))) end
  return name, (info and info.level) or 0
end

-- session.mobs["npcId:level"] = { npcId, name, level, kills, own, mob, skin, skinForeign, ... }
local function mobEntry(session, npcId, name, level)
  local key = npcId .. ":" .. level
  local entry = session.mobs[key]
  if not entry then
    entry = { npcId = npcId, level = level, kills = 0 }
    session.mobs[key] = entry
  end
  if name then
    entry.name = name
    session.names[npcId] = name
    learnName(npcId, name)
  end
  return entry
end

-- npcId of a name (kills reported by name only): seen in this session, else learned earlier.
-- Several creatures can share a name; the one of this session wins.
local function npcIdOfName(session, name)
  for npcId, known in pairs(session.names) do
    if known == name then return npcId end
  end
  return LZ.npcIdOfName(name) or 0
end

-- Kills -------------------------------------------------------------------------
--
-- A kill record keeps every kind of report it got, in order of arrival, with the delay after the
-- first one (kill.sources). Each kind counts at most once per death, so two mobs of the same name
-- dying together stay two kills. The K line is written KILL_DELAY after the first report and
-- rewritten when a later report changes it (another source, a better "by", the GUID of a kill that
-- was known by name only).

local function hasSource(kill, by)
  for _, source in ipairs(kill.sources) do
    if source.by == by then return true end
  end
  return false
end

-- "self:0.0,xp:0.1,loot:4.8"
local function sourcesText(kill)
  local parts = {}
  for i, source in ipairs(kill.sources) do
    parts[i] = ("%s:%.1f"):format(source.by, source.dt)
  end
  return table.concat(parts, ",")
end

-- K|t|npcId|level|mapId|by|sources
local function writeKill(session, kill)
  -- own kills count for the entry the kill belongs to now (entry and "by" may change later)
  local ownEntry = (kill.by == "self" or kill.by == "pet") and kill.entry or nil
  if ownEntry ~= kill.ownEntry then
    local totals = session.totals
    if kill.ownEntry then
      kill.ownEntry.own = kill.ownEntry.own - 1
      totals.killsOwn = totals.killsOwn - 1
    end
    if ownEntry then
      ownEntry.own = (ownEntry.own or 0) + 1
      totals.killsOwn = (totals.killsOwn or 0) + 1
    end
    kill.ownEntry = ownEntry
  end

  local line = ("K|%d|%d|%d|%d|%s|%s"):format(kill.t, kill.npcId, kill.level, kill.mapId, kill.by,
    sourcesText(kill))
  local prefix = ("K|%d|"):format(kill.t)
  local written = kill.logIndex and session.log[kill.logIndex]
  if type(written) == "string" and written:sub(1, #prefix) == prefix then
    session.log[kill.logIndex] = line
  else
    table.insert(session.log, line)
    kill.logIndex = #session.log
  end
  LZ.logChanged()
end

-- Reports one death. guid may be nil (XP chat line: name only). Returns the kill record.
local function reportKill(guid, name, by)
  guid, name = plain(guid), plain(name)
  local session = LZ.session
  local now = GetTime()

  -- another report of a known death: note it, rewrite the K line if it is already written
  local function update(kill)
    if not hasSource(kill, by) then
      table.insert(kill.sources, { by = by, dt = now - kill.at })
      if BY_RANK[by] > BY_RANK[kill.by] then kill.by = by end
      if kill.logIndex then writeKill(session, kill) end
    end
    return kill
  end

  if guid and killed[guid] then return update(killed[guid]) end

  local npcId
  if guid then
    local unitType
    unitType, npcId = parseGUID(guid)
    if (unitType ~= "Creature" and unitType ~= "Vehicle") or not npcId then return nil end

    -- the XP chat line came first: that kill (name only) gets this GUID
    local mobName, level = mobInfo(guid, name)
    for i = #recentKills, 1, -1 do
      local k = recentKills[i]
      if now - k.at > MERGE_WINDOW then break end
      if not k.guid and k.name == mobName then
        local old = k.entry
        old.kills = old.kills - 1
        local oldKey = old.npcId .. ":" .. old.level
        if old.kills == 0 and session.mobs[oldKey] == old and not old.mob and not old.skin then
          session.mobs[oldKey] = nil
        end
        k.guid, k.npcId, k.level = guid, npcId, level
        k.entry = mobEntry(session, npcId, mobName, level)
        k.entry.kills = k.entry.kills + 1
        killed[guid] = k
        engaged[guid] = nil
        if hasSource(k, by) then
          if k.logIndex then writeKill(session, k) end -- new npcId and level
          return k
        end
        return update(k)
      end
    end
  elseif name then
    -- name only: a recent kill of that name this kind has not reported yet
    for i = #recentKills, 1, -1 do
      local k = recentKills[i]
      if now - k.at > MERGE_WINDOW then break end
      if k.name == name and not hasSource(k, by) then return update(k) end
    end
    npcId = npcIdOfName(session, name)
  else
    return nil
  end

  local mobName, level = mobInfo(guid, name)
  local kill = {
    guid = guid, npcId = npcId, name = mobName, level = level, by = by, at = now, t = LZ.now(),
    mapId = LZ.currentMap(), sources = { { by = by, dt = 0 } },
  }
  kill.entry = mobEntry(session, npcId, mobName, level)
  kill.entry.kills = kill.entry.kills + 1
  session.totals.kills = session.totals.kills + 1
  if guid then
    killed[guid] = kill
    engaged[guid] = nil
  end
  table.insert(recentKills, kill)
  while recentKills[1] and now - recentKills[1].at > MERGE_WINDOW * 2 do table.remove(recentKills, 1) end
  lastKill = kill

  if C_Timer and C_Timer.After then
    C_Timer.After(KILL_DELAY, LZ.protect("kill timer", function() writeKill(session, kill) end))
  else
    writeKill(session, kill)
  end
  return kill
end

local function onPartyKill(attackerGUID, targetGUID)
  attackerGUID = plain(attackerGUID)
  if not isCreature(targetGUID) then return end
  local by = "group"
  if attackerGUID and attackerGUID == playerGUID then
    by = "self"
  elseif attackerGUID and petGUID and attackerGUID == petGUID then
    by = "pet"
  end
  reportKill(targetGUID, nil, by)
end

local function onUnitDied(guid)
  guid = plain(guid)
  if guid and (engaged[guid] or killed[guid]) then reportKill(guid, nil, "died") end
end

-- true if someone outside the player's group tapped the unit (no kill credit, no loot)
local function tapDenied(unit)
  if UnitIsTapDenied then return plain(UnitIsTapDenied(unit)) end
  if UnitIsTapped then return UnitIsTapped(unit) and not UnitIsTappedByPlayer(unit) end
  return false
end

local function checkUnit(unit)
  if type(unit) ~= "string" then return end
  local guid = plain(UnitGUID(unit))
  if not isCreature(guid) then return end
  local kill = killed[guid]
  if kill then
    -- counted already: only note that the corpse was seen
    if not hasSource(kill, "seen") and plain(UnitIsDead(unit)) then reportKill(guid, nil, "seen") end
    return
  end
  remember(unit)
  if plain(UnitIsDead(unit)) then
    if engaged[guid] and not tapDenied(unit) then reportKill(guid, plain(UnitName(unit)), "seen") end
  elseif plain(UnitAffectingCombat(unit)) and not tapDenied(unit) then
    engaged[guid] = true
  end
end

local MAX_NAMEPLATES = 40
local ticker

local function scanUnits()
  for _, unit in ipairs(UNIT_TOKENS) do
    if UnitExists(unit) then checkUnit(unit) end
  end
  for i = 1, MAX_NAMEPLATES do
    local unit = "nameplate" .. i
    if UnitExists(unit) then checkUnit(unit) end
  end
end

-- Loot --------------------------------------------------------------------------

local function onLootReady()
  -- LOOT_READY and LOOT_OPENED both arrive; read the slots once they are filled
  if loot and next(loot.slots) then return end

  local kind, target, targetUnsure
  local now = GetTime()
  if IsFishingLoot and IsFishingLoot() then
    kind = "fish"
  elseif lastGather and now - lastGather.at <= GATHER_WINDOW then
    kind, target, targetUnsure = lastGather.kind, lastGather.target, lastGather.unsure
  end
  lastGather = nil
  local hover = lastHover and now - lastHover.at <= HOVER_WINDOW and lastHover.name or nil

  finishWaiting() -- a new window: the previous one cannot wait for its money any longer
  loot = loot or { kind = kind, money = GetMoney(), target = target, targetUnsure = targetUnsure, hover = hover,
    itemIds = {} }
  loot.slots = {}
  for slot = 1, GetNumLootItems() do
    local guid = GetLootSourceInfo and plain((GetLootSourceInfo(slot)))
    local link = GetLootSlotLink(slot)
    local _, _, quantity = GetLootSlotInfo(slot)
    local slotType = GetLootSlotType and GetLootSlotType(slot)
    loot.slots[slot] = {
      guid = guid,
      itemId = link and tonumber(link:match("item:(%d+)")),
      count = (quantity and quantity > 0) and quantity or 1,
      money = slotType == 2 or (not slotType and not link), -- LOOT_SLOT_MONEY
    }
    loot.firstGuid = loot.firstGuid or guid
    if isCreature(guid) then mobInfo(guid) end -- corpse is usually target or mouseover now
    -- an opened bag item: find out which one while it is still in the bags
    if isItem(guid) and not loot.itemIds[guid] then loot.itemIds[guid] = openedItemId(guid) end
  end
  rememberCorpse(loot)
end

local function onSlotCleared(slot)
  local info = loot and loot.slots[slot]
  if info then info.taken = true end
end

local function kindOf(guid, gatherKind)
  local unitType = parseGUID(guid)
  if gatherKind then return gatherKind end
  if unitType == "Creature" or unitType == "Vehicle" then return "mob" end
  if unitType == "GameObject" then return "object" end
  if unitType == "Item" then return "item" end
  return "other"
end

-- Writes the L lines of a closed loot window: one per source, copper to the first source.
local function finishWindow(window)
  local bySource, order = {}, {}
  local function itemsOf(key)
    if not bySource[key] then
      bySource[key] = {}
      order[#order + 1] = key
    end
    return bySource[key]
  end
  -- every source something was taken from gets a line (coins too, even if their money is unknown)
  for _, info in pairs(window.slots) do
    if info.taken then
      local items = itemsOf(info.guid or "none")
      if info.itemId then items[info.itemId] = (items[info.itemId] or 0) + info.count end
    end
  end
  local copper = GetMoney() - window.money
  if copper < 0 then copper = 0 end
  if copper > 0 then itemsOf(window.firstGuid or "none") end

  local session = LZ.session
  local totals = session.totals
  local mapId = LZ.currentMap()
  for _, key in ipairs(order) do
    local guid = key ~= "none" and key or nil
    local unitType, sourceId = parseGUID(guid)
    if unitType == "Item" then sourceId = window.itemIds[guid] end
    if unitType == "GameObject" then
      if window.target then
        LZ.learnObjectName(sourceId, window.target, window.targetUnsure)
      else
        LZ.learnObjectName(sourceId, window.hover, true)
      end
    end
    local kind = kindOf(guid, window.kind)
    local parts = {}
    for itemId, count in pairs(bySource[key]) do
      parts[#parts + 1] = itemId .. ":" .. count
      totals.items = totals.items + count
    end
    local money = (guid == window.firstGuid) and copper or 0
    -- skinning a looted corpse is not "again": the key includes the kind
    local lootKey = guid and (kind .. guid)
    local again = lootKey and looted[lootKey] and 1 or 0
    if lootKey then looted[lootKey] = true end

    -- creatures: counted also when someone else killed them (e.g. skinning their kills)
    local level, own = 0, 0
    if (unitType == "Creature" or unitType == "Vehicle") and sourceId then
      local name
      name, level = mobInfo(guid)
      -- loot rights: tapped by player or group; a corpse we did not see die counts as kill
      if kind == "mob" then reportKill(guid, name, "loot") end
      own = (killed[guid] or looted["mob" .. guid]) and 1 or 0
      local entry = mobEntry(session, sourceId, name, level)
      if again == 0 then
        entry[kind] = (entry[kind] or 0) + 1
        if own == 0 then entry[kind .. "Foreign"] = (entry[kind .. "Foreign"] or 0) + 1 end
      end
    end

    totals.money = totals.money + money
    if again == 0 then
      totals.loots = totals.loots + 1
      totals.kinds[kind] = (totals.kinds[kind] or 0) + 1
    end
    LZ.log(("L|%d|%s|%d|%d|%d|%d|%s|%d|%d"):format(LZ.now(), kind, sourceId or 0, level, mapId, money,
      table.concat(parts, ","), again, own))
  end
end

-- The client changes the money only after LOOT_CLOSED (about 0.1 s later; PLAYER_MONEY). A window
-- whose coins were taken but not yet credited waits for PLAYER_MONEY (at most MONEY_WAIT seconds).
finishWaiting = function()
  -- take, then process: a window is finished at most once, even if finishWindow fails
  local window = waiting
  waiting = nil
  if window then finishWindow(window) end
end

local function onLootClosed()
  -- take, then process: a window is closed at most once
  local window = loot
  loot = nil
  if not window or not window.slots then return end
  local coins = false
  for _, info in pairs(window.slots) do
    if info.money and info.taken then coins = true end
  end
  if coins and GetMoney() == window.money then
    finishWaiting() -- an older window still waiting: finish it first
    waiting = window
    if C_Timer and C_Timer.After then
      C_Timer.After(MONEY_WAIT, LZ.protect("loot money timer", function()
        if waiting == window then finishWaiting() end
      end))
    end
  else
    finishWindow(window)
  end
end

local function onMoney()
  if waiting then finishWaiting() end
end

-- Gathering ---------------------------------------------------------------------

local function gatherKind(spellId)
  spellId = plain(spellId)
  if not spellId then return nil end
  return GATHER_SPELLS[spellId] or gatherKindByName[spellName(spellId) or ""]
end

-- World tooltip (an object under the cursor, no unit, no item): its first line is the object's name.
local function worldTooltipName(tooltip)
  if not tooltip:IsShown() or tooltip:GetOwner() ~= UIParent then return nil end
  if tooltip.GetUnit and tooltip:GetUnit() then return nil end
  if tooltip.GetItem and tooltip:GetItem() then return nil end
  local line = _G.GameTooltipTextLeft1
  local text = line and plain(line:GetText())
  if type(text) == "string" and text ~= "" then return text end
end

-- The cast is sent with the name of its target: for mining, herbs and opening the object's name. In
-- dungeons that name is empty, but the world tooltip of the object still is readable: it is taken
-- when the cast starts (the object is under the cursor then), so a long cast (opening a chest takes
-- 5 s) does not matter.
local function onSpellSent(unit, target, _, spellId)
  if unit ~= "player" then return end
  local kind = gatherKind(spellId)
  if not kind then
    castTarget = nil
    return
  end
  target = plain(target)
  local unsure = false
  if type(target) ~= "string" or target == "" then
    unsure = true
    target = worldTooltipName(GameTooltip)
      or (lastHover and GetTime() - lastHover.at <= HOVER_WINDOW and lastHover.name) or nil
  end
  castTarget = { kind = kind, name = target, unsure = unsure }
end

local function onSpellcast(unit, _, spellId)
  if unit ~= "player" then return end
  local kind = gatherKind(spellId)
  if not kind then return end
  local cast = castTarget and castTarget.kind == kind and castTarget or nil
  lastGather = { kind = kind, at = GetTime(), target = cast and cast.name, unsure = cast and cast.unsure }
  castTarget = nil
end

local function onTooltipShow(tooltip)
  if not LZ.session then return end
  local name = worldTooltipName(tooltip)
  if name then lastHover = { name = name, at = GetTime() } end
end

local function onUseContainerItem(bag, slot)
  if not LZ.session then return end
  local getItemId = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
  local itemId = getItemId and plain(getItemId(bag, slot))
  if type(itemId) == "number" then lastUsedItem = { itemId = itemId, at = GetTime() } end
end

-- installed once; they only record while a session runs
if GameTooltip and GameTooltip.HookScript then
  GameTooltip:HookScript("OnShow", LZ.protect("tooltip", onTooltipShow))
end
if hooksecurefunc then
  if C_Container and C_Container.UseContainerItem then
    hooksecurefunc(C_Container, "UseContainerItem", LZ.protect("bag item", onUseContainerItem))
  elseif UseContainerItem then
    hooksecurefunc("UseContainerItem", LZ.protect("bag item", onUseContainerItem))
  end
end

-- Experience -------------------------------------------------------------------
--
-- Each XP gain (PLAYER_XP_UPDATE) is split 0.5 s later, when the other events have arrived:
--   mob    the amounts of XP chat lines ("<mob> dies, you gain N experience.") – exact per kill;
--          without chat lines (other client), a kill within 2 s gets the gain
--   quest  the amount QUEST_TURNED_IN reported
--   other  the rest (exploring areas, ...)

local XP_TOTAL = { mob = "xpMob", quest = "xpQuest", other = "xpOther" }

local function attributeXP(session, t, gained, at)
  local totals = session.totals
  local function add(kind, amount, id)
    totals.xp = (totals.xp or 0) + amount
    totals[XP_TOTAL[kind]] = (totals[XP_TOTAL[kind]] or 0) + amount
    table.insert(session.log, ("X|%d|%s|%d|%d"):format(t, kind, amount, id or 0))
    LZ.logChanged()
  end
  local now = GetTime()

  while chatXP[1] and now - chatXP[1].at > CHAT_XP_WAIT do table.remove(chatXP, 1) end
  while gained > 0 and chatXP[1] do
    local line = chatXP[1]
    local amount = math.min(gained, line.amount)
    add("mob", amount, line.kill and line.kill.npcId)
    if line.kill then line.kill.xp = (line.kill.xp or 0) + amount end
    line.amount = line.amount - amount
    gained = gained - amount
    if line.amount <= 0 then table.remove(chatXP, 1) end
  end

  while pendingQuests[1] and now - pendingQuests[1].at > QUEST_XP_WAIT do table.remove(pendingQuests, 1) end
  while gained > 0 and pendingQuests[1] do
    local quest = pendingQuests[1]
    local amount = math.min(gained, quest.xp)
    add("quest", amount, quest.questId)
    quest.xp = quest.xp - amount
    gained = gained - amount
    if quest.xp <= 0 then table.remove(pendingQuests, 1) end
  end

  if gained > 0 then
    if not chatXPWorks and lastKill and math.abs(at - lastKill.at) <= 2 then
      add("mob", gained, lastKill.npcId)
    else
      add("other", gained)
    end
  end
end

local function onXPUpdate(unit)
  if unit and unit ~= "player" then return end
  local xp, xpMax = plain(UnitXP("player")), plain(UnitXPMax("player"))
  if not xp or not xpMax then return end
  local gained = xp - lastXP
  -- XP went down: level-up, the rest of the old level plus the new progress
  if gained < 0 then gained = (lastXPMax - lastXP) + xp end
  lastXP, lastXPMax = xp, xpMax
  if gained <= 0 then return end

  local session, t, at = LZ.session, LZ.now(), GetTime()
  if C_Timer and C_Timer.After then
    C_Timer.After(0.5, LZ.protect("XP timer", function() attributeXP(session, t, gained, at) end))
  else
    attributeXP(session, t, gained, at)
  end
end

-- "<mob> dies, you gain 450 experience." The amount already includes rested/group bonus.
local function onXPChat(text)
  text = plain(text)
  if not xpPattern then xpPattern = makePattern(_G.COMBATLOG_XPGAIN_FIRSTPERSON) end
  local args = match(xpPattern, text)
  if not args then return end
  local name, amount = args[1], tonumber((tostring(args[2] or ""):gsub("[^%d]", "")))
  if type(name) ~= "string" or name == "" or not amount or amount <= 0 then return end
  chatXPWorks = true
  table.insert(chatXP, { kill = reportKill(nil, name, "xp"), amount = amount, at = GetTime() })
end

-- Q|t|questId|xp|copper
local function onQuestTurnedIn(questId, xpReward, moneyReward)
  local totals = LZ.session.totals
  questId, xpReward, moneyReward = plain(questId) or 0, plain(xpReward) or 0, plain(moneyReward) or 0
  totals.quests = (totals.quests or 0) + 1
  totals.questMoney = (totals.questMoney or 0) + moneyReward
  LZ.log(("Q|%d|%d|%d|%d"):format(LZ.now(), questId, xpReward, moneyReward))
  if xpReward > 0 then table.insert(pendingQuests, { questId = questId, xp = xpReward, at = GetTime() }) end
end

-- Start/stop --------------------------------------------------------------------

local EVENTS = {
  PARTY_KILL = onPartyKill,
  UNIT_DIED = onUnitDied,
  CHAT_MSG_COMBAT_XP_GAIN = onXPChat,
  UNIT_HEALTH = checkUnit,
  UNIT_FLAGS = checkUnit,
  LOOT_READY = onLootReady,
  LOOT_OPENED = onLootReady,
  LOOT_SLOT_CLEARED = onSlotCleared,
  LOOT_CLOSED = onLootClosed,
  PLAYER_MONEY = onMoney,
  UNIT_SPELLCAST_SENT = onSpellSent,
  UNIT_SPELLCAST_SUCCEEDED = onSpellcast,
  UNIT_PET = function() petGUID = plain(UnitGUID("pet")) end,
  PLAYER_XP_UPDATE = onXPUpdate,
  PLAYER_TARGET_CHANGED = function() checkUnit("target") end,
  UPDATE_MOUSEOVER_UNIT = function() checkUnit("mouseover") end,
  NAME_PLATE_UNIT_ADDED = checkUnit,
  NAME_PLATE_UNIT_REMOVED = checkUnit, -- nameplates vanish when the mob dies
  QUEST_TURNED_IN = onQuestTurnedIn,
}

local function reset()
  engaged, killed, recentKills, looted, lastGather, loot, waiting = {}, {}, {}, {}, nil, nil, nil
  castTarget, lastHover, lastUsedItem = nil, nil, nil
  lastKill, pendingQuests, chatXP, chatXPWorks, seen = nil, {}, {}, false, {}
end

function LZ.startTracking()
  if not gatherKindByName then buildGatherNames() end
  reset()
  playerGUID = plain(UnitGUID("player"))
  petGUID = plain(UnitGUID("pet"))
  lastXP, lastXPMax = UnitXP("player"), UnitXPMax("player")
  LZ.session.mobs = LZ.session.mobs or {}
  for event, handler in pairs(EVENTS) do LZ.on(event, handler) end
  if ticker then ticker:Cancel() end
  ticker = C_Timer and C_Timer.NewTicker and C_Timer.NewTicker(0.25, LZ.protect("unit scan", scanUnits))
end

function LZ.stopTracking()
  finishWaiting()
  for event in pairs(EVENTS) do LZ.off(event) end
  if ticker then ticker:Cancel() end
  ticker = nil
  reset()
end
