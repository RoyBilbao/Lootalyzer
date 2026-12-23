-- Evaluates one session from its log: totals, value per hour, mobs by name + level with drops,
-- gathering sources and all items with their value.
--
-- Item value depends on the setting LootalyzerDB.settings.priceSource (see LZ.itemValue): the vendor
-- price (GetItemInfo, sell price), the auction house price (from Auctionator's scans, if that addon is
-- loaded) or the higher of both. Items the client has not loaded yet count as 0 and are reported as
-- pending (GET_ITEM_INFO_RECEIVED brings them later); items without any price count as 0 and are
-- reported as unpriced.
--
-- An opened bag item (clam, lockbox: loot kind "item") no longer counts with its own value if this
-- session looted the same item before: its contents replace it. Each opening takes off the value of
-- one looted copy (oldest first), at most as many as were looted; which copy was really opened is not
-- known. The value is taken off the item list, the totals and the source that looted the container
-- (mob or gathering row); drop counts and rates stay as they were looted.

local _, LZ = ...
local L = LZ.L

local CREATURE_KINDS = { mob = true, skin = true, pickpocket = true }
local OWN_BY = { self = true, pet = true }
local XP_MATCH = 3 -- seconds between a kill and its XP line

-- Items ---------------------------------------------------------------------------

local itemCache = {} -- itemId -> info, only once the client knows the item

local function getItemInfo(itemId)
  if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(itemId) end
  return GetItemInfo(itemId)
end

-- { itemId, name, quality, icon, sellPrice, known }; known = false while the client loads the item
function LZ.itemInfo(itemId)
  local info = itemCache[itemId]
  if info then return info end
  local name, _, quality, _, _, _, _, _, _, icon, sellPrice = getItemInfo(itemId)
  if not icon and GetItemInfoInstant then icon = select(5, GetItemInfoInstant(itemId)) end
  info = { itemId = itemId, name = name, quality = quality, icon = icon, sellPrice = sellPrice, known = name ~= nil }
  if info.known then itemCache[itemId] = info end
  return info
end

-- Prices --------------------------------------------------------------------------
--
-- priceSource: "best" (default: the highest price known from any source), "auction" (auction house
-- price; the vendor price where none is known, e.g. for soulbound items) or "vendor". An auction house
-- price counts after the auction house cut of 5 %, as that is what a sale brings. Without Auctionator
-- only vendor prices exist ("best" is then the vendor price); the chosen setting is kept for when it is
-- loaded again.

local PRICE_SOURCES = { vendor = true, auction = true, best = true }
local CALLER_ID = "Lootalyzer" -- Auctionator's API wants the name of the calling addon
local AUCTION_CUT = 0.05

local function auctionApi()
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if type(api) == "table" and type(api.GetAuctionPriceByItemID) == "function" then return api end
end

-- true if auction house prices can be read (Auctionator is loaded)
function LZ.hasAuctionPrices() return auctionApi() ~= nil end

-- Auction house price of one item (copper) and the age of that price in days (nil if older than
-- three weeks); nil if none is known.
function LZ.auctionPrice(itemId)
  local api = auctionApi()
  if not api then return nil end
  local ok, price = pcall(api.GetAuctionPriceByItemID, CALLER_ID, itemId)
  if not ok or type(price) ~= "number" or price <= 0 then return nil end
  local age
  if api.GetAuctionAgeByItemID then
    local okAge, days = pcall(api.GetAuctionAgeByItemID, CALLER_ID, itemId)
    if okAge and type(days) == "number" then age = days end
  end
  return price, age
end

-- The price source chosen in the settings (also when Auctionator is missing); "best" if none was chosen.
function LZ.chosenPriceSource()
  local source = LZ.db and LZ.db.settings and LZ.db.settings.priceSource
  if PRICE_SOURCES[source] then return source end
  return "best"
end

-- The price source in effect: the chosen one, or "vendor" while Auctionator is missing.
function LZ.priceSource()
  local source = LZ.chosenPriceSource()
  if source ~= "vendor" and not auctionApi() then return "vendor" end
  return source
end

function LZ.priceSourceName(source) return L["PRICE_" .. (source or LZ.priceSource()):upper()] end

-- What selling one item on the auction house brings (after the cut); nil if no price is known.
function LZ.auctionValue(itemId)
  local price = LZ.auctionPrice(itemId)
  if price then return math.floor(price * (1 - AUCTION_CUT)) end
end

-- Vendor price of one item (copper); nil if it has none or the client is still loading it.
function LZ.vendorPrice(itemId)
  local info = LZ.itemInfo(itemId)
  if info.known and info.sellPrice and info.sellPrice > 0 then return info.sellPrice end
end

-- Value of one item and where it comes from ("vendor" or "auction"); nil, "pending" while the client
-- loads the item; nil, nil without any price.
function LZ.itemValue(itemId)
  local info = LZ.itemInfo(itemId)
  if not info.known then return nil, "pending" end
  local vendor = LZ.vendorPrice(itemId)
  local source = LZ.priceSource()
  if source ~= "vendor" then
    local auction = LZ.auctionValue(itemId)
    if auction and (source == "auction" or not vendor or auction > vendor) then return auction, "auction" end
  end
  if vendor then return vendor, "vendor" end
  return nil, nil
end

-- Log -----------------------------------------------------------------------------

local function fields(line)
  local out = {}
  for field in (line .. "|"):gmatch("([^|]*)|") do out[#out + 1] = field end
  return out
end

local function parseItems(text)
  local items = {}
  for id, count in (text or ""):gmatch("(%d+):(%d+)") do
    items[#items + 1] = { itemId = tonumber(id), count = tonumber(count) }
  end
  return items
end

-- Splits session.log into kills, loots, xp and quests.
function LZ.parseLog(session)
  local kills, loots, xp, quests = {}, {}, {}, {}
  for _, line in ipairs(session.log or {}) do
    local f = fields(line)
    local tag = f[1]
    if tag == "K" then
      kills[#kills + 1] = { t = tonumber(f[2]) or 0, npcId = tonumber(f[3]) or 0, level = tonumber(f[4]) or 0,
        mapId = tonumber(f[5]) or 0, by = f[6], sources = f[7] }
    elseif tag == "L" then
      loots[#loots + 1] = { t = tonumber(f[2]) or 0, kind = f[3], sourceId = tonumber(f[4]) or 0,
        level = tonumber(f[5]) or 0, mapId = tonumber(f[6]) or 0, copper = tonumber(f[7]) or 0,
        items = parseItems(f[8]), again = f[9] == "1", own = f[10] ~= "0" }
    elseif tag == "X" then
      xp[#xp + 1] = { t = tonumber(f[2]) or 0, kind = f[3], amount = tonumber(f[4]) or 0, id = tonumber(f[5]) or 0 }
    elseif tag == "Q" then
      quests[#quests + 1] = { t = tonumber(f[2]) or 0, questId = tonumber(f[3]) or 0, xp = tonumber(f[4]) or 0,
        copper = tonumber(f[5]) or 0 }
    end
  end
  return kills, loots, xp, quests
end

-- Summary -------------------------------------------------------------------------

local function npcName(session, npcId)
  local name = session.names and session.names[npcId]
  if not name and LZ.npcName then name = LZ.npcName(npcId) end
  return name
end

local function sortedValues(map, less)
  local list = {}
  for _, value in pairs(map) do list[#list + 1] = value end
  table.sort(list, less)
  return list
end

-- drops[kind .. ":" .. itemId] = { itemId, kind, count, windows, value }
local function addDrops(drops, loot, valueOf)
  for _, item in ipairs(loot.items) do
    local key = loot.kind .. ":" .. item.itemId
    local drop = drops[key]
    if not drop then
      drop = { itemId = item.itemId, kind = loot.kind, count = 0, windows = 0, value = 0 }
      drops[key] = drop
    end
    drop.count = drop.count + item.count
    drop.windows = drop.windows + 1
    drop.value = drop.value + valueOf(item.itemId, item.count)
  end
end

-- rate = share of the loot windows of that kind that had the item
local function dropRows(drops, windowsByKind)
  local rows = sortedValues(drops, function(a, b)
    if a.kind ~= b.kind then return a.kind < b.kind end
    if a.windows ~= b.windows then return a.windows > b.windows end
    return a.itemId < b.itemId
  end)
  for _, drop in ipairs(rows) do
    local windows = windowsByKind[drop.kind] or 0
    drop.rate = windows > 0 and math.min(1, drop.windows / windows) or 0
  end
  return rows
end

local function mostKilledLevel(kills, npcId)
  local counts, best, bestCount = {}, 0, 0
  for _, kill in ipairs(kills) do
    if kill.npcId == npcId then
      counts[kill.level] = (counts[kill.level] or 0) + 1
      if counts[kill.level] > bestCount then best, bestCount = kill.level, counts[kill.level] end
    end
  end
  return best
end

local function summarizeMobs(session, kills, loots, xp, valueOf)
  local mobs = {}
  local function mob(npcId, level)
    local key = npcId .. ":" .. level
    local row = mobs[key]
    if not row then
      row = { key = key, npcId = npcId, name = npcName(session, npcId), level = level, kills = 0, ownKills = 0,
        lootWindows = 0, skins = 0, skinsForeign = 0, pickpockets = 0, xp = 0, copper = 0, itemValue = 0,
        dropMap = {}, windowsByKind = {} }
      mobs[key] = row
    end
    return row
  end

  for _, kill in ipairs(kills) do
    local row = mob(kill.npcId, kill.level)
    row.kills = row.kills + 1
    if OWN_BY[kill.by] then row.ownKills = row.ownKills + 1 end
  end

  -- XP of a kill: the X line belongs to the K line with the same npcId at the same time
  local used = {}
  for _, line in ipairs(xp) do
    if line.kind == "mob" then
      local best
      for i, kill in ipairs(kills) do
        if not used[i] and kill.npcId == line.id and math.abs(kill.t - line.t) <= XP_MATCH
          and (not best or math.abs(kill.t - line.t) < math.abs(kills[best].t - line.t)) then
          best = i
        end
      end
      if best then used[best] = true end
      local level = best and kills[best].level or mostKilledLevel(kills, line.id)
      local row = mob(line.id, level)
      row.xp = row.xp + line.amount
    end
  end

  for _, loot in ipairs(loots) do
    if CREATURE_KINDS[loot.kind] and loot.sourceId ~= 0 then
      local row = mob(loot.sourceId, loot.level)
      if not loot.again then
        if loot.kind == "mob" then row.lootWindows = row.lootWindows + 1 end
        if loot.kind == "skin" then
          row.skins = row.skins + 1
          if not loot.own then row.skinsForeign = row.skinsForeign + 1 end
        end
        if loot.kind == "pickpocket" then row.pickpockets = row.pickpockets + 1 end
        row.windowsByKind[loot.kind] = (row.windowsByKind[loot.kind] or 0) + 1
      end
      row.copper = row.copper + loot.copper
      addDrops(row.dropMap, loot, valueOf)
      for _, item in ipairs(loot.items) do row.itemValue = row.itemValue + valueOf(item.itemId, item.count) end
      row.itemValue = row.itemValue - (loot.openedValue or 0)
    end
  end

  local rows = sortedValues(mobs, function(a, b)
    local ka, kb = a.kills + a.skins, b.kills + b.skins
    if ka ~= kb then return ka > kb end
    if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
    return a.key < b.key
  end)
  for _, row in ipairs(rows) do
    row.xpPerKill = (row.kills > 0 and row.xp > 0) and math.floor(row.xp / row.kills + 0.5) or nil
    row.drops = dropRows(row.dropMap, row.windowsByKind)
    row.dropMap, row.windowsByKind = nil, nil
  end
  return rows
end

-- Gathering and other sources (objects, items, fishing), by kind + source id
-- Sources other than creatures, by kind and id. Fishing is grouped by zone instead: its source is
-- always the bobber. For opened bag items the id is the item's (0 = not known).
local function summarizeNodes(loots, valueOf)
  local nodes = {}
  for _, loot in ipairs(loots) do
    if not CREATURE_KINDS[loot.kind] then
      local fishing = loot.kind == "fish"
      local key = fishing and ("fish:map:" .. loot.mapId) or (loot.kind .. ":" .. loot.sourceId)
      local row = nodes[key]
      if not row then
        row = { key = key, kind = loot.kind, sourceId = not fishing and loot.sourceId or 0,
          mapId = fishing and loot.mapId or nil, nodes = 0, gathers = 0, items = 0,
          copper = 0, itemValue = 0, dropMap = {} }
        nodes[key] = row
      end
      row.gathers = row.gathers + 1
      if not loot.again then row.nodes = row.nodes + 1 end
      row.copper = row.copper + loot.copper
      for _, item in ipairs(loot.items) do
        row.items = row.items + item.count
        row.itemValue = row.itemValue + valueOf(item.itemId, item.count)
      end
      row.itemValue = row.itemValue - (loot.openedValue or 0)
      addDrops(row.dropMap, loot, valueOf)
    end
  end
  local rows = sortedValues(nodes, function(a, b)
    if a.gathers ~= b.gathers then return a.gathers > b.gathers end
    return a.key < b.key
  end)
  for _, row in ipairs(rows) do
    row.drops = dropRows(row.dropMap, { [row.kind] = row.gathers })
    row.dropMap = nil
  end
  return rows
end

-- Marks the looted containers that were opened later in the session: opened[itemId] = copies used up,
-- loot.openedValue = value taken off the loot window that brought them.
local function markOpened(loots, valueOf)
  local looted, opened = {}, {} -- itemId -> list of { loot, count } not yet opened
  for _, loot in ipairs(loots) do
    local itemId = loot.kind == "item" and loot.sourceId or 0
    local entry = itemId ~= 0 and looted[itemId] and looted[itemId][1]
    if entry then
      entry.count = entry.count - 1
      if entry.count == 0 then table.remove(looted[itemId], 1) end
      entry.loot.openedValue = (entry.loot.openedValue or 0) + valueOf(itemId, 1)
      opened[itemId] = (opened[itemId] or 0) + 1
    end
    for _, item in ipairs(loot.items) do
      looted[item.itemId] = looted[item.itemId] or {}
      table.insert(looted[item.itemId], { loot = loot, count = item.count })
    end
  end
  return opened
end

local function zoneNames(session)
  local names = {}
  for mapId, name in pairs(session.zones or {}) do
    names[#names + 1] = type(name) == "string" and name or L.MAP:format(tonumber(mapId) or 0)
  end
  table.sort(names)
  return names
end

-- Full evaluation of one session (see the file header).
function LZ.summarize(session)
  local kills, loots, xp, quests = LZ.parseLog(session)

  local items, pending, unpriced = {}, 0, 0
  local function itemRow(itemId)
    local row = items[itemId]
    if not row then
      local unitValue, source = LZ.itemValue(itemId)
      row = { itemId = itemId, count = 0, unitValue = unitValue, source = source, value = 0, kinds = {} }
      items[itemId] = row
    end
    return row
  end
  local function valueOf(itemId, count)
    return (itemRow(itemId).unitValue or 0) * count
  end

  local opened = markOpened(loots, valueOf)
  local kinds, copper, lootWindows, itemCount = {}, 0, 0, 0
  for _, loot in ipairs(loots) do
    copper = copper + loot.copper
    if not loot.again then lootWindows = lootWindows + 1 end
    local kind = kinds[loot.kind]
    if not kind then
      kind = { kind = loot.kind, windows = 0, items = 0, copper = 0, itemValue = 0 }
      kinds[loot.kind] = kind
    end
    if not loot.again then kind.windows = kind.windows + 1 end
    kind.copper = kind.copper + loot.copper
    for _, item in ipairs(loot.items) do
      local row = itemRow(item.itemId)
      row.count = row.count + item.count
      row.kinds[loot.kind] = true
      kind.items = kind.items + item.count
      kind.itemValue = kind.itemValue + valueOf(item.itemId, item.count)
      itemCount = itemCount + item.count
    end
    kind.itemValue = kind.itemValue - (loot.openedValue or 0)
  end

  local itemValue, openedCount, openedValue = 0, 0, 0
  for _, row in pairs(items) do
    row.opened = opened[row.itemId] or 0
    row.value = (row.unitValue or 0) * (row.count - row.opened)
    openedCount = openedCount + row.opened
    openedValue = openedValue + (row.unitValue or 0) * row.opened
    itemValue = itemValue + row.value
    if row.source == "pending" then
      pending = pending + row.count
    elseif not row.unitValue then
      unpriced = unpriced + row.count
    end
    local list = {}
    for kind in pairs(row.kinds) do list[#list + 1] = kind end
    table.sort(list)
    row.kinds = list
  end

  local xpBy = { mob = 0, quest = 0, other = 0 }
  for _, line in ipairs(xp) do xpBy[line.kind] = (xpBy[line.kind] or 0) + line.amount end
  local xpTotal = xpBy.mob + xpBy.quest + xpBy.other
  local questCopper = 0
  for _, quest in ipairs(quests) do questCopper = questCopper + quest.copper end

  local ownKills, killsBy = 0, {}
  for _, kill in ipairs(kills) do
    if OWN_BY[kill.by] then ownKills = ownKills + 1 end
    killsBy[kill.by] = (killsBy[kill.by] or 0) + 1
  end

  local summary = {
    session = session,
    running = not session.stopped,
    zones = zoneNames(session),
    totals = {
      kills = #kills, ownKills = ownKills, lootWindows = lootWindows, items = itemCount, copper = copper,
      questCopper = questCopper, itemValue = itemValue, pendingItems = pending, unpricedItems = unpriced,
      openedItems = openedCount, openedValue = openedValue,
      total = copper + questCopper + itemValue, xp = xpTotal, xpMob = xpBy.mob, xpQuest = xpBy.quest,
      xpOther = xpBy.other, quests = #quests,
    },
    killsBy = killsBy,
    kinds = sortedValues(kinds, function(a, b)
      if a.windows ~= b.windows then return a.windows > b.windows end
      return a.kind < b.kind
    end),
    mobs = summarizeMobs(session, kills, loots, xp, valueOf),
    nodes = summarizeNodes(loots, valueOf),
    items = sortedValues(items, function(a, b)
      if a.value ~= b.value then return a.value > b.value end
      if a.count ~= b.count then return a.count > b.count end
      return a.itemId < b.itemId
    end),
  }
  LZ.updateRates(summary)
  return summary
end

-- Sets the active seconds and the per hour values of a summary; for a running session the time moves
-- on without new log lines, so the window calls this again every second.
function LZ.updateRates(summary)
  local session = summary.session
  local seconds = LZ.sessionSeconds and LZ.sessionSeconds(session) or session.activeSeconds or 0
  local hours = seconds / 3600
  local function perHour(value) return hours > 0 and math.floor(value / hours + 0.5) or nil end
  local t = summary.totals
  summary.seconds = seconds
  t.totalPerHour = perHour(t.total)
  t.xpPerHour = perHour(t.xp)
end

-- Formatting ------------------------------------------------------------------------

-- "12g 3s 40c" with coin colours; 0 -> "0c"
function LZ.formatMoney(copper)
  copper = math.floor(copper or 0)
  local negative = copper < 0
  copper = math.abs(copper)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = ("|cffffd70a%dg|r"):format(g) end
  if s > 0 then parts[#parts + 1] = ("|cffc7c7cf%ds|r"):format(s) end
  if c > 0 or #parts == 0 then parts[#parts + 1] = ("|cffeda55f%d%s|r"):format(c, L.COPPER_SYMBOL) end
  return (negative and "-" or "") .. table.concat(parts, " ")
end

function LZ.formatDuration(seconds)
  seconds = math.floor(seconds or 0)
  return ("%dh %02dm"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60)
end

-- "1:02:03" (hours, minutes, seconds) for a running clock
function LZ.formatClock(seconds)
  seconds = math.floor(seconds or 0)
  return ("%d:%02d:%02d"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
end

function LZ.formatLevel(level)
  if level == -1 then return "??" end
  if not level or level == 0 then return "?" end
  return tostring(level)
end

-- 12345 -> "12,345"
function LZ.formatNumber(n)
  local text = tostring(math.floor(n or 0))
  local out = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""):gsub("^%-,", "-"))
end
