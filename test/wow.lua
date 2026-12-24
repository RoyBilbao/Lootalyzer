-- A small stand-in for the WoW client: the API functions the addon calls, a clock that only moves
-- when a test says so (with C_Timer), units, loot slots and events. Like in the client, the API is
-- global. Usage in a test file:
--   local W = dofile(TEST_DIR .. "/wow.lua")
--   W.loadAddon()               -- runs the addon files in TOC order
--   W.fire("ADDON_LOADED", "Lootalyzer")
--   W.test("name", function() ... W.check("what", condition) ... end)

local W = {
  units = {},   -- unit token -> { guid, name, level, dead, combat, tapDenied }
  loot = {},    -- loot slots: { guid, itemId, count }
  printed = {}, -- lines the addon printed
  player = { guid = "Player-1-0000AAAA", name = "Testy", level = 40, xp = 1000, xpMax = 100000, money = 0 },
  locale = "enUS",
}

-- Clock and timers ---------------------------------------------------------------

local clock, timers, timerSeq = 1000, {}, 0

function GetTime() return clock end
function time() return 1796700000 + math.floor(clock) end
date = os.date

local function addTimer(delay, f, interval)
  timerSeq = timerSeq + 1
  local timer = { at = clock + delay, f = f, interval = interval, seq = timerSeq }
  timer.Cancel = function() timer.cancelled = true end
  table.insert(timers, timer)
  return timer
end

C_Timer = {
  After = function(delay, f) addTimer(delay, f) end,
  NewTicker = function(interval, f) return addTimer(interval, f, interval) end,
}

-- Moves the clock forward and runs the timers that come due, in order.
function W.advance(seconds)
  local target = clock + seconds
  while true do
    table.sort(timers, function(a, b)
      if a.at ~= b.at then return a.at < b.at end
      return a.seq < b.seq
    end)
    local timer = timers[1]
    if not timer or timer.at > target + 1e-9 then break end
    table.remove(timers, 1)
    clock = timer.at
    if not timer.cancelled then
      timer.f()
      if timer.interval then
        timer.at = clock + timer.interval
        table.insert(timers, timer)
      end
    end
  end
  clock = target
end

function W.clock() return clock end

-- Frames and events --------------------------------------------------------------
--
-- Widgets keep what the tests look at (shown state, parent, text, scripts, events, enabled, point);
-- every other widget method is accepted and does nothing.

local frames = {}  -- every widget, in creation order
local named = {}   -- global name -> widget

local function noop() end

local Widget = {}
-- methods start with a capital letter (unknown ones do nothing); data fields are lower case
local widgetMeta = { __index = function(_, key)
  if Widget[key] then return Widget[key] end
  if type(key) == "string" and key:find("^%u") then return noop end
end }

local function newWidget(kind, name, parent)
  local w = setmetatable({ kind = kind, name = name, parent = parent, shown = true, events = {}, scripts = {},
    enabled = true, width = 0, height = 0, scroll = 0 }, widgetMeta)
  table.insert(frames, w)
  if name then
    named[name] = w
    _G[name] = w
  end
  return w
end

function Widget:GetName() return self.name end
function Widget:GetParent() return self.parent end
function Widget:SetParent(parent) self.parent = parent end
function Widget:Show()
  local was = self.shown
  self.shown = true
  if not was and self.scripts.OnShow and self:IsVisible() then self.scripts.OnShow(self) end
end
function Widget:Hide()
  local was = self:IsVisible()
  self.shown = false
  if was and self.scripts.OnHide then self.scripts.OnHide(self) end
end
function Widget:SetShown(shown) if shown then self:Show() else self:Hide() end end
function Widget:IsShown() return self.shown end
function Widget:IsVisible()
  if not self.shown then return false end
  if self.parent and self.parent.IsVisible then return self.parent:IsVisible() end
  return true
end
function Widget:SetScript(name, f) self.scripts[name] = f end
function Widget:GetScript(name) return self.scripts[name] end
function Widget:HookScript(name, f)
  local old = self.scripts[name]
  self.scripts[name] = function(...) if old then old(...) end f(...) end
end
function Widget:RegisterEvent(event) self.events[event] = true end
function Widget:UnregisterEvent(event) self.events[event] = nil end
function Widget:UnregisterAllEvents() self.events = {} end
function Widget:SetText(text) self.text = text end
function Widget:GetText() return self.text end
function Widget:SetSize(width, height) self.width, self.height = width, height end
function Widget:SetWidth(width) self.width = width end
function Widget:SetHeight(height) self.height = height end
function Widget:GetWidth() return self.width end
function Widget:GetHeight() return self.height end
function Widget:GetCenter() return 100, 100 end
function Widget:GetEffectiveScale() return 1 end
function Widget:GetFrameLevel() return 1 end
function Widget:SetPoint(...) self.point = { ... } end
function Widget:GetPoint() return table.unpack(self.point or { "CENTER", nil, "CENTER", 0, 0 }) end
function Widget:Enable() self.enabled = true end
function Widget:Disable() self.enabled = false end
function Widget:IsEnabled() return self.enabled end
function Widget:EnableMouse(enabled) self.mouse = enabled end
function Widget:SetChecked(checked) self.checked = checked and true or false end
function Widget:GetChecked() return self.checked end
function Widget:SetVerticalScroll(offset) self.scroll = offset end
function Widget:GetVerticalScroll() return self.scroll end
function Widget:CreateTexture() return newWidget("Texture", nil, self) end
function Widget:CreateFontString() return newWidget("FontString", nil, self) end
function Widget:Click(button)
  if self.enabled and self.scripts.OnClick then self.scripts.OnClick(self, button or "LeftButton") end
end
function Widget:StartMoving() end
function Widget:StopMovingOrSizing() end

function CreateFrame(kind, name, parent, template)
  local w = newWidget(kind, name, parent)
  w.template = template
  if template == "UIPanelScrollFrameTemplate" then w.ScrollBar = newWidget("Slider", nil, w) end
  if template == "UIPanelCloseButton" then w.scripts.OnClick = function() if parent then parent:Hide() end end end
  return w
end

UIParent = newWidget("Frame", "UIParent")
Minimap = newWidget("Frame", "Minimap", UIParent)
GameTooltip = newWidget("GameTooltip", "GameTooltip", UIParent)
GameTooltip.shown = false
function GameTooltip:SetOwner(owner) self.owner, self.lines = owner, {} end
function GameTooltip:AddLine(text) table.insert(self.lines, text) end
function GameTooltip:SetHyperlink(link) table.insert(self.lines, link) end
function GameTooltip:GetOwner() return self.owner end
GameTooltipTextLeft1 = newWidget("FontString", "GameTooltipTextLeft1", GameTooltip)

-- The tooltip of an object under the cursor (owned by UIParent, no unit, no item).
function W.hover(name, owner)
  GameTooltip:Hide()
  GameTooltip:SetOwner(owner or UIParent, "ANCHOR_CURSOR")
  GameTooltipTextLeft1:SetText(name)
  GameTooltip:Show()
end

-- Confirmation dialogs: StaticPopup_Show keeps the open one in W.popup; W.answerPopup(true) accepts it.
StaticPopupDialogs = {}
function StaticPopup_Show(which, arg1, arg2, data)
  local dialog = StaticPopupDialogs[which]
  W.popup = { which = which, text = dialog.text:format(arg1, arg2), data = data, dialog = dialog }
end
function W.answerPopup(accept)
  local popup = W.popup
  W.popup = nil
  if accept and popup.dialog.OnAccept then popup.dialog.OnAccept(nil, popup.data) end
end

-- hooksecurefunc([table,] name, hook): the hook runs after the original
function hooksecurefunc(a, b, c)
  local tbl, name, hook = a, b, c
  if type(a) == "string" then tbl, name, hook = _G, a, b end
  local original = tbl[name]
  tbl[name] = function(...)
    local results = table.pack(original(...))
    hook(...)
    return table.unpack(results, 1, results.n)
  end
end
UISpecialFrames = {}
tinsert = table.insert
function GetCursorPosition() return 0, 0 end

function W.fire(event, ...)
  for _, frame in ipairs(frames) do
    if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
  end
end

-- Texts of all visible font strings below a widget (default: everything), in creation order.
function W.texts(root)
  local out = {}
  for _, w in ipairs(frames) do
    if w.kind == "FontString" and w.text and w.text ~= "" and w:IsVisible() then
      local inside = not root
      local p = w.parent
      while not inside and p do
        if p == root then inside = true end
        p = p.parent
      end
      if inside then out[#out + 1] = w.text end
    end
  end
  return out
end

-- Text without colour codes and textures, to compare with plain strings.
function W.plain(text)
  return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""))
end

-- true if some visible text (plain) contains the pattern (plain find)
function W.shows(fragment, root)
  for _, text in ipairs(W.texts(root)) do
    if W.plain(text):find(fragment, 1, true) then return true end
  end
  return false
end

-- Visible buttons whose first cell (plain) contains the fragment, e.g. a row of a table.
function W.rowsWith(fragment)
  local out = {}
  for _, w in ipairs(frames) do
    if w.kind == "Button" and w.cells and w:IsVisible() then
      local first = w.cells[1] and w.cells[1].shown and w.cells[1].text
      if first and W.plain(first):find(fragment, 1, true) then out[#out + 1] = w end
    end
  end
  return out
end

-- Creatures the client has cached: W.creatures[npcId] = name, shown by the tooltip of a creature link
-- (secret inside an instance, as in the client).
W.creatures = {}
C_TooltipInfo = {
  GetHyperlink = function(link)
    local npcId = tonumber(link:match("^unit:Creature%-0%-0%-0%-0%-(%d+)%-"))
    local name = npcId and W.creatures[npcId]
    if name and W.instance then name = W.secret(name) end
    return { lines = { { leftText = name } } }
  end,
}

-- Secret values (dungeons): W.secret(value) hands a value over that addons cannot read.
local secrets = setmetatable({}, { __mode = "k" })
function W.secret(value)
  local box = { value = value }
  secrets[box] = true
  return box
end
function issecretvalue(value) return type(value) == "table" and secrets[value] == true end

-- Units --------------------------------------------------------------------------

local function unit(token)
  if token == "player" then
    local p = W.player
    return { guid = p.guid, name = p.name, level = p.level }
  end
  return W.units[token]
end

function UnitGUID(token) local u = unit(token) return u and u.guid end
function UnitName(token) local u = unit(token) return u and u.name end
function UnitLevel(token) local u = unit(token) return u and u.level or 0 end
function UnitExists(token) return unit(token) ~= nil end
function UnitIsPlayer(token) return token == "player" end
function UnitIsDead(token) local u = unit(token) return u and u.dead or false end
function UnitAffectingCombat(token) local u = unit(token) return u and u.combat or false end
function UnitIsTapDenied(token) local u = unit(token) return u and u.tapDenied or false end
function UnitClass() return "Druid", "DRUID" end
function UnitFactionGroup() return "Alliance" end
function UnitXP() return W.player.xp end
function UnitXPMax() return W.player.xpMax end
function GetMoney() return W.player.money end
function GetRealmName() return "" end
function GetLocale() return W.locale end
function GetBuildInfo() return "1.60.1", "71346" end

-- Creature GUID "Creature-0-server-instance-zone-npcId-spawn"
function W.creature(npcId, spawn)
  return ("Creature-0-1-2-3-%d-%s"):format(npcId, spawn or "0000000001")
end

-- GameObject GUID "GameObject-0-server-instance-zone-objectId-spawn"
function W.object(objectId, spawn)
  return ("GameObject-0-1-2-3-%d-%s"):format(objectId, spawn or "0000000001")
end

-- Bags: W.bags[bag][slot] = { itemId, guid } (item GUIDs "Item-server-0-hex" carry no item id).
W.bags = {}
NUM_BAG_SLOTS = 4
local function bagItem(bag, slot) return W.bags[bag] and W.bags[bag][slot] end
local function useContainerItem() end
C_Container = {
  GetContainerNumSlots = function(bag) return W.bags[bag] and 16 or 0 end,
  GetContainerItemID = function(bag, slot) local item = bagItem(bag, slot) return item and item.itemId end,
}
ItemLocation = {}
function ItemLocation:CreateFromBagAndSlot(bag, slot) return { bag = bag, slot = slot } end
C_Item = {
  DoesItemExist = function(location) return bagItem(location.bag, location.slot) ~= nil end,
  GetItemID = function(location) local item = bagItem(location.bag, location.slot) return item and item.itemId end,
}
local function getItemGUID(location) local item = bagItem(location.bag, location.slot) return item and item.guid end

-- Right click on a bag item.
function W.useBagItem(bag, slot) C_Container.UseContainerItem(bag, slot) end

-- A gathering cast as the client sends it: SENT with the target name, then SUCCEEDED.
function W.cast(spellId, target)
  W.fire("UNIT_SPELLCAST_SENT", "player", target or "", "Cast-3-1", spellId)
  W.advance(1.5)
  W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-1", spellId)
end

-- Puts a creature on a unit token, e.g. W.setUnit("target", { guid = ..., name = ..., level = 36 }).
function W.setUnit(token, info)
  W.units[token] = info
end

-- Map, spells, loot --------------------------------------------------------------

-- W.map = map id of the player (nil in a dungeon); W.instance = { name, type, id } (nil: open world)
W.map = 2548
function GetInstanceInfo()
  local i = W.instance
  if not i then return "Kalimdor", "none", 0, "", 0, 0, false, 1 end
  return i.name, i.type or "party", 1, "Normal", 5, 0, false, i.id
end
function IsInInstance() return W.instance ~= nil, W.instance and (W.instance.type or "party") or "none" end
function GetRealZoneText() return W.instance and W.instance.name or "Riverglades" end

C_Map = {
  GetBestMapForUnit = function() return W.map end,
  GetMapInfo = function(mapId) return { name = mapId == 2548 and "Riverglades" or "Map " .. mapId } end,
}

local SPELLS = { [2575] = "Mining", [2366] = "Herb Gathering", [8613] = "Skinning", [921] = "Pick Pocket",
  [3365] = "Opening" }
C_Spell = { GetSpellName = function(spellId) return SPELLS[spellId] end }

COMBATLOG_XPGAIN_FIRSTPERSON = "%s dies, you gain %d experience."
UNKNOWNOBJECT = "Unknown"

-- Items the client knows: W.items[itemId] = { name, quality, sellPrice, icon }; others are "loading"
-- (GetItemInfo returns nil) until a test calls W.itemArrives.
W.items = {
  [4306] = { name = "Silk Cloth", quality = 1, sellPrice = 150, icon = 132905 },
  [2592] = { name = "Wool Cloth", quality = 1, sellPrice = 33, icon = 132911 },
  [4304] = { name = "Thick Leather", quality = 1, sellPrice = 75, icon = 134256 },
  [4234] = { name = "Heavy Leather", quality = 1, sellPrice = 60, icon = 134257 },
  [2772] = { name = "Iron Ore", quality = 1, sellPrice = 150, icon = 134579 },
  [5637] = { name = "Large Fang", quality = 1, sellPrice = 50, icon = 133725 },
  [12203] = { name = "Red Wolf Meat", quality = 1, sellPrice = 87, icon = 133970 },
  [3164] = { name = "Discolored Worg Heart", quality = 1, sellPrice = 0, icon = 134339 },
}
W.loading = {} -- itemId -> info, delivered by W.itemArrives

function GetItemInfo(itemId)
  local item = W.items[itemId]
  if not item then return nil end
  return item.name, "item:" .. itemId, item.quality, 40, 0, "Trade Goods", "", 20, "", item.icon, item.sellPrice
end
function GetItemInfoInstant(itemId)
  local item = W.items[itemId] or W.loading[itemId]
  return itemId, "Trade Goods", "", "", item and item.icon or 134400
end
function W.itemArrives(itemId)
  W.items[itemId] = W.loading[itemId]
  W.loading[itemId] = nil
  W.fire("GET_ITEM_INFO_RECEIVED", itemId, true)
end

ITEM_QUALITY_COLORS = {
  [0] = { r = 0.62, g = 0.62, b = 0.62 }, [1] = { r = 1, g = 1, b = 1 }, [2] = { r = 0.12, g = 1, b = 0 },
  [3] = { r = 0, g = 0.44, b = 0.87 }, [4] = { r = 0.64, g = 0.21, b = 0.93 },
}

W.fishing = false -- the open loot window is fishing loot
function IsFishingLoot() return W.fishing end
function GetNumLootItems() return #W.loot end
function GetLootSourceInfo(slot) return W.loot[slot] and W.loot[slot].guid end
function GetLootSlotLink(slot)
  local s = W.loot[slot]
  return s and s.itemId and ("|cffffffff|Hitem:%d::::::::40:::::|h[Item]|h|r"):format(s.itemId)
end
function GetLootSlotInfo(slot)
  local s = W.loot[slot]
  if s and not s.itemId then return nil, "Coins", 0 end
  return nil, nil, s and s.count or 1
end
function GetLootSlotType(slot)
  local s = W.loot[slot]
  if not s then return 0 end
  return s.itemId and 1 or 2 -- LOOT_SLOT_ITEM, LOOT_SLOT_MONEY
end

-- Loots all slots of one window: { { guid, itemId, count }, ... } (a slot without itemId holds the
-- coins), copper = money in the window. The events come as the client sends them (traced in game):
-- READY, OPENED, READY again, SLOT_CLEARED (the coin slot twice), CLOSED twice, and the
-- money only after the window closed (PLAYER_MONEY about 0.1 s later).
-- opts.money = "after" (default), "before" (already credited when the slots clear) or "never"
function W.lootWindow(slots, copper, opts)
  local when = opts and opts.money or "after"
  copper = copper or 0
  W.loot = slots
  W.fire("LOOT_READY", true)
  W.advance(0.25)
  W.fire("LOOT_OPENED", true, false)
  W.fire("LOOT_READY", true)
  W.advance(0.35)
  if when == "before" and copper > 0 then
    W.player.money = W.player.money + copper
    W.fire("PLAYER_MONEY")
  end
  for slot, info in ipairs(slots) do
    W.fire("LOOT_SLOT_CLEARED", slot)
    if not info.itemId then W.fire("LOOT_SLOT_CLEARED", slot) end
  end
  W.fire("LOOT_CLOSED")
  W.fire("LOOT_CLOSED")
  W.loot = {}
  if when == "after" and copper > 0 then
    W.advance(0.12)
    W.player.money = W.player.money + copper
    W.fire("PLAYER_MONEY")
  end
end

-- Output and slash commands ------------------------------------------------------

function print(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
  table.insert(W.printed, table.concat(parts, " "))
end

SlashCmdList = {}

function W.slash(command)
  SlashCmdList.LOOTALYZER(command or "")
end

-- WoW (Lua 5.1) helpers missing in Lua 5.3
unpack = table.unpack
format = string.format
function strtrim(text) return (text:gsub("^%s+", ""):gsub("%s+$", "")) end
function strsplit(sep, text)
  local out = {}
  for part in (text .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
  return table.unpack(out)
end

-- Addon --------------------------------------------------------------------------

-- Runs the addon files like the client: each gets the addon name and the shared namespace table.
function W.loadAddon()
  W.ns = {}
  for file in ADDON_FILES:gmatch("[^;]+") do
    local chunk = assert(loadfile(ADDON_DIR .. "/" .. file))
    chunk("Lootalyzer", W.ns)
  end
  return W.ns
end

-- A fresh client with the addon loaded and logged in. db = LootalyzerDB as saved before (nil = none).
function W.start(db)
  frames, timers = { UIParent, Minimap, GameTooltip }, {}
  UISpecialFrames = {}
  for name in pairs(named) do
    if name ~= "UIParent" and name ~= "Minimap" and name ~= "GameTooltip" and name ~= "GameTooltipTextLeft1" then
      _G[name], named[name] = nil, nil
    end
  end
  W.units, W.loot, W.printed = {}, {}, {}
  W.player.money = 0
  W.bags, W.fishing, W.popup = {}, false, nil
  W.map, W.instance, W.creatures = 2548, nil, {}
  GameTooltip.scripts = {}
  C_Container.UseContainerItem = useContainerItem -- the addon hooks it again when loaded
  C_Item.GetItemGUID = getItemGUID
  LootalyzerDB = db
  W.loadAddon()
  W.fire("ADDON_LOADED", "Lootalyzer")
  W.fire("PLAYER_LOGIN")
  return W.ns
end

-- Results ------------------------------------------------------------------------

TEST_FAILURES = 0
local current

function W.check(what, condition, details)
  if condition then return true end
  TEST_FAILURES = TEST_FAILURES + 1
  io.write(("  FAIL  %s: %s\n"):format(current or "?", what))
  if details then io.write("        " .. tostring(details):gsub("\n", "\n        ") .. "\n") end
  return false
end

function W.test(name, f)
  current = name
  local before = TEST_FAILURES
  local ok, err = pcall(f)
  if not ok then
    TEST_FAILURES = TEST_FAILURES + 1
    io.write(("  ERROR %s: %s\n"):format(name, tostring(err)))
  elseif TEST_FAILURES == before then
    io.write(("  ok    %s\n"):format(name))
  end
  current = nil
end

return W
