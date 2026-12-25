-- The Lootalyzer window: a list of all sessions and the detail page of one session (with ◀ ▶ to
-- the previous/next session), opened by the minimap button or /lz show. A bar at the top starts and
-- stops sessions and shows the running one. While the window is open it checks every second: clock and
-- per hour values of the running session move on; its pages are evaluated and drawn again only when
-- its log changed (LZ.logVersion). Other sessions are drawn once.
-- Item values follow the price setting (see Summary.lua and Settings.lua); items the client is still
-- loading are filled in when GET_ITEM_INFO_RECEIVED arrives.

local _, LZ = ...
local L = LZ.L

local WIDTH, HEIGHT = 850, 590
local PAD = 18
local CONTENT_WIDTH = WIDTH - 2 * PAD
local CANVAS_WIDTH = CONTENT_WIDTH - 28 -- room for the scroll bar
local ROW_HEIGHT = 18
local ICON = "Interface\\Icons\\INV_Misc_Bag_10"

local GOLD = { 1, 0.82, 0 }
local GREY = { 0.6, 0.6, 0.6 }
local GREEN = { 0.36, 0.77, 0.48 }


local frame          -- main window (created on first use)
local view = "list"  -- "list" or "detail"
local detailIndex    -- number of the session shown on the detail page
local detailSession  -- that session (numbers move when an older session is deleted)
local expanded = {}  -- mob/node keys whose drops are shown
local live = {}      -- summary of the running session and the log version it was made from
local runningRow     -- list row of the running session (its times move on every second)

-- Helpers -------------------------------------------------------------------------

local function qualityColor(quality)
  local color = ITEM_QUALITY_COLORS and quality and ITEM_QUALITY_COLORS[quality]
  if not color then return "|cffffffff" end
  local function byte(v) return math.floor(v * 255 + 0.5) end
  return ("|cff%02x%02x%02x"):format(byte(color.r), byte(color.g), byte(color.b))
end

local function itemText(itemId)
  local info = LZ.itemInfo(itemId)
  local icon = info.icon and ("|T%s:14:14:0:0|t "):format(info.icon) or ""
  if not info.known then return icon .. "|cff999999" .. L.ITEM_ID:format(itemId) .. "|r" end
  return icon .. qualityColor(info.quality) .. info.name .. "|r"
end

local function kindName(kind) return L["KIND_" .. kind:upper()] end

local function mobName(row)
  return ("%s (%s)"):format(row.name or L.NPC:format(row.npcId), LZ.formatLevel(row.level))
end

local function zoneName(session, mapId)
  local name = mapId and session.zones and session.zones[mapId]
  if type(name) == "string" then return name end
  return (mapId and mapId > 0) and L.MAP:format(mapId) or L.UNKNOWN_ZONE
end

local UNSURE_MARK = " |cff7f7f7f*|r" -- after an object name that may belong to another object

-- "Mining: Iron Deposit", "Fishing: Riverglades", "Item: Small Barnacled Clam"; objects whose name was
-- never learned by id ("Mining: Object 1735"); an unsure object name gets a grey asterisk
local function sourceName(row, session)
  local kind = kindName(row.kind)
  if row.kind == "fish" then return kind .. ": " .. zoneName(session, row.mapId) end
  if row.sourceId == 0 then return kind end
  if row.kind == "item" then return kind .. ": " .. itemText(row.sourceId) end
  local name, unsure = LZ.objectName(row.sourceId)
  if not name then return kind .. ": " .. L.OBJECT:format(row.sourceId) end
  return kind .. ": " .. name .. (unsure and UNSURE_MARK or "")
end


local function count(n) return n > 0 and LZ.formatNumber(n) or "|cff7f7f7f-|r" end

local function money(copper) return (copper and copper ~= 0) and LZ.formatMoney(copper) or "|cff7f7f7f-|r" end

local function sessionDate(session)
  return session.started and date("%Y-%m-%d %H:%M", session.started) or "?"
end

local function levelProgress(level, xp, xpMax)
  if not level then return "?" end
  if not xp or not xpMax or xpMax <= 0 then return tostring(level) end
  return ("%d (%.1f%%)"):format(level, xp / xpMax * 100)
end

local function hideTooltip() GameTooltip:Hide() end

local function runningIndex() return LZ.session and LZ.indexOf(LZ.session) end

-- Names learned later (creatures met in a dungeon, asked for outside): drawn again with them.
function LZ.namesLearned()
  live.summary = nil
  if frame and frame:IsShown() then LZ.refreshWindow() end
end

-- Summary of a session; the running one is evaluated again only when its log changed.
local function summaryOf(session)
  if session ~= LZ.session then return LZ.summarize(session) end
  if live.session ~= session or live.version ~= LZ.logVersion or not live.summary then
    live.session, live.version = session, LZ.logVersion
    live.summary = LZ.summarize(session)
  else
    LZ.updateRates(live.summary)
  end
  return live.summary
end

-- Summary of the running session (nil if none), shared with the small window.
function LZ.liveSummary()
  return LZ.session and summaryOf(LZ.session)
end

-- true if the running session's log changed since its summary was made
local function liveChanged()
  return LZ.session ~= nil and (live.session ~= LZ.session or live.version ~= LZ.logVersion)
end

-- Canvas: rows of text cells in a scroll frame --------------------------------------
--
-- columns = { { x, width, align }, ... }; a row gets one text per column.

local Canvas = {}
Canvas.__index = Canvas

local function newCanvas(parent)
  local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(CANVAS_WIDTH, 1)
  scroll:SetScrollChild(child)
  return setmetatable({ scroll = scroll, child = child, rows = {}, used = 0, y = 0 }, Canvas)
end

function Canvas:reset()
  for i = 1, self.used do self.rows[i]:Hide() end
  self.used, self.y = 0, 0
end

function Canvas:space(height) self.y = self.y + height end

local function newRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row.cells = {}
  local highlight = row:CreateTexture(nil, "HIGHLIGHT")
  highlight:SetAllPoints()
  highlight:SetColorTexture(1, 1, 1, 0.08)
  local stripe = row:CreateTexture(nil, "BACKGROUND")
  stripe:SetAllPoints()
  stripe:SetColorTexture(1, 1, 1, 0.03)
  row.stripe = stripe
  row:SetScript("OnClick", function(self) if self.onClick then self.onClick() end end)
  row:SetScript("OnEnter", function(self) if self.onEnter then self.onEnter(self) end end)
  row:SetScript("OnLeave", hideTooltip)
  return row
end

-- opts: font, color (all cells), height, stripe, onClick, onEnter
function Canvas:add(columns, texts, opts)
  opts = opts or {}
  self.used = self.used + 1
  local row = self.rows[self.used]
  if not row then
    row = newRow(self.child)
    self.rows[self.used] = row
  end
  local height = opts.height or ROW_HEIGHT
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", self.child, "TOPLEFT", 0, -self.y)
  row:SetSize(CANVAS_WIDTH, height)
  for i, column in ipairs(columns) do
    local cell = row.cells[i]
    if not cell then
      cell = row:CreateFontString(nil, "OVERLAY")
      cell:SetWordWrap(false)
      row.cells[i] = cell
    end
    cell:SetFontObject(opts.font or "GameFontHighlightSmall")
    cell:ClearAllPoints()
    cell:SetPoint("LEFT", row, "LEFT", column[1], 0)
    cell:SetWidth(column[2])
    cell:SetJustifyH(column[3] or "LEFT")
    local color = opts.color or { 1, 1, 1 }
    cell:SetTextColor(color[1], color[2], color[3])
    cell:SetText(texts[i] or "")
    cell:Show()
  end
  for i = #columns + 1, #row.cells do row.cells[i]:Hide() end
  row.onClick, row.onEnter = opts.onClick, opts.onEnter
  row:EnableMouse(opts.onClick ~= nil or opts.onEnter ~= nil)
  if opts.stripe then row.stripe:Show() else row.stripe:Hide() end
  row:Show()
  self.y = self.y + height
  return row
end

function Canvas:heading(text)
  self:space(6)
  self:add({ { 4, CANVAS_WIDTH - 8 } }, { text }, { font = "GameFontNormal", color = GOLD, height = 22 })
end

function Canvas:note(text)
  self:add({ { 4, CANVAS_WIDTH - 8 } }, { text }, { color = GREY })
end

function Canvas:finish()
  self.child:SetHeight(math.max(self.y, 1))
end

-- List of sessions ------------------------------------------------------------------

local LIST_COLUMNS = {
  { 4, 30, "RIGHT" }, { 44, 120 }, { 170, 100 }, { 276, 150 }, { 432, 60, "RIGHT" }, { 498, 100, "RIGHT" },
  { 604, 90, "RIGHT" }, { 700, 80, "RIGHT" },
}
local LIST_TITLES = { "", "COL_STARTED", "COL_CHARACTER", "COL_ZONE", "COL_ACTIVE", "COL_TOTAL_VALUE", "COL_PER_HOUR",
  "COL_XP_HOUR" } -- text keys (Locale.lua); the first column is "#"

local function makeHeader(parent, columns, titles)
  local header = CreateFrame("Frame", nil, parent)
  header:SetSize(CANVAS_WIDTH, ROW_HEIGHT)
  for i, column in ipairs(columns) do
    local text = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("LEFT", header, "LEFT", column[1], 0)
    text:SetWidth(column[2])
    text:SetJustifyH(column[3] or "LEFT")
    if titles[i] == "" then text:SetText("#") else LZ.setText(text, titles[i]) end
  end
  return header
end

local showDetail
local confirmDelete

local function listTexts(index, session, summary)
  local t = summary.totals
  local zone = summary.zones[1] or "?"
  if #summary.zones > 1 then zone = zone .. (" +%d"):format(#summary.zones - 1) end
  local started = sessionDate(session)
  if summary.running then started = started .. (" |cff5cc47a(%s)|r"):format(L.RUNNING) end
  return {
    tostring(index), started, session.character or "?", zone, LZ.formatDuration(summary.seconds),
    money(t.total), money(t.totalPerHour), t.xpPerHour and LZ.formatNumber(t.xpPerHour) or "-",
  }
end

local function renderList()
  local canvas = frame.listCanvas
  canvas:reset()
  runningRow = nil
  local sessions = LZ.db.sessions
  if #sessions == 0 then
    canvas:space(8)
    canvas:note(L.NO_SESSIONS)
    canvas:finish()
    return
  end

  -- the running session first, then the newest
  local order = {}
  for i = #sessions, 1, -1 do
    if not sessions[i].stopped then table.insert(order, 1, i) else order[#order + 1] = i end
  end
  for n, index in ipairs(order) do
    local session = sessions[index]
    local row = canvas:add(LIST_COLUMNS, listTexts(index, session, summaryOf(session)), {
      stripe = n % 2 == 0,
      onClick = function() showDetail(index) end,
    })
    if session == LZ.session then runningRow = row end
  end
  canvas:finish()
end

-- Detail page of one session ------------------------------------------------------

local MOB_COLUMNS = {
  { 4, 250 }, { 260, 50, "RIGHT" }, { 316, 44, "RIGHT" }, { 366, 50, "RIGHT" }, { 422, 56, "RIGHT" },
  { 484, 56, "RIGHT" }, { 546, 100, "RIGHT" }, { 652, 120, "RIGHT" },
}
local DROP_COLUMNS = { { 28, 296 }, { 330, 80 }, { 416, 50, "RIGHT" }, { 472, 60, "RIGHT" }, { 652, 120, "RIGHT" } }
local NODE_COLUMNS = {
  { 4, 250 }, { 260, 50, "RIGHT" }, { 316, 60, "RIGHT" }, { 382, 50, "RIGHT" }, { 546, 100, "RIGHT" },
  { 652, 120, "RIGHT" },
}
local ITEM_COLUMNS = { { 4, 300 }, { 310, 60, "RIGHT" }, { 376, 100, "RIGHT" }, { 482, 120, "RIGHT" }, { 616, 160 } }

-- item tooltip with the prices Lootalyzer knows and the one it counts
local function itemTooltip(itemId)
  return function(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. itemId)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Lootalyzer", 1, 0.82, 0)
    local vendor = LZ.vendorPrice(itemId)
    GameTooltip:AddLine(L.VENDOR_PRICE:format(vendor and L.EACH:format(LZ.formatMoney(vendor)) or L.NO_PRICE), 1, 1, 1)
    if LZ.hasAuctionPrices() then
      local auction, age = LZ.auctionPrice(itemId)
      local text = auction and L.EACH:format(LZ.formatMoney(auction)) or L.NO_PRICE
      if auction then
        if not age then
          text = text .. " " .. L.AGE_OLD
        elseif age == 0 then
          text = text .. " " .. L.AGE_TODAY
        else
          text = text .. " " .. L.AGE_DAYS:format(age)
        end
      end
      GameTooltip:AddLine(L.AUCTION_PRICE:format(text), 1, 1, 1)
    end
    local value, source = LZ.itemValue(itemId)
    if value then
      local from = source == "auction" and L.AFTER_CUT or LZ.priceSourceName(source)
      GameTooltip:AddLine(L.COUNTED:format(LZ.formatMoney(value), from), 0.36, 0.77, 0.48)
    elseif source == "pending" then
      GameTooltip:AddLine(L.STILL_LOADING, 0.6, 0.6, 0.6)
    else
      GameTooltip:AddLine(L.COUNTED_ZERO, 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
  end
end

-- first line as title; nil lines are left out
local function textTooltip(...)
  local lines = {}
  for i = 1, select("#", ...) do
    local line = select(i, ...)
    if line then lines[#lines + 1] = line end
  end
  return function(row)
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    for i, line in ipairs(lines) do
      if i == 1 then GameTooltip:AddLine(line, 1, 0.82, 0) else GameTooltip:AddLine(line, 1, 1, 1) end
    end
    GameTooltip:Show()
  end
end

-- tooltip of a gathering or other source
local function sourceTooltip(row, session, hasDrops)
  local click = hasDrops and L.CLICK_ITEMS or nil
  if row.kind == "fish" then
    return textTooltip(sourceName(row, session), L.LOOTED_CATCHES, click)
  end
  if row.kind == "item" then
    if row.sourceId == 0 then
      return textTooltip(sourceName(row, session), L.ITEM_UNKNOWN, L.LOOTED_OPENED, click)
    end
    return function(widget)
      GameTooltip:SetOwner(widget, "ANCHOR_RIGHT")
      GameTooltip:SetHyperlink("item:" .. row.sourceId)
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(L.LOOTED_OPENED, 1, 1, 1)
      if click then GameTooltip:AddLine(click, 1, 1, 1) end
      GameTooltip:Show()
    end
  end
  local id = row.sourceId > 0 and L.OBJECT_ID:format(row.sourceId) or nil
  local _, unsure = LZ.objectName(row.sourceId)
  return textTooltip(sourceName(row, session), id, unsure and L.NAME_UNSURE or nil, L.NODES_HELP, click)
end

local renderDetail

local function toggle(key)
  expanded[key] = not expanded[key] or nil
  local offset = frame.detailCanvas.scroll:GetVerticalScroll()
  renderDetail()
  frame.detailCanvas.scroll:SetVerticalScroll(offset)
end

local function addDrops(canvas, drops)
  for _, drop in ipairs(drops) do
    canvas:add(DROP_COLUMNS, {
      itemText(drop.itemId), kindName(drop.kind), LZ.formatNumber(drop.count), ("%.0f%%"):format(drop.rate * 100),
      money(drop.value),
    }, { onEnter = itemTooltip(drop.itemId) })
  end
end

local function setTile(tile, value, sub)
  tile.value:SetText(value)
  tile.sub:SetText(sub or "")
end

-- title, navigation and tiles of the detail page (the parts that move with the clock)
local function renderDetailTop(session, summary)
  local sessions = LZ.db.sessions
  local t = summary.totals
  local title = ("#%d  %s  %s"):format(detailIndex, sessionDate(session), session.character or "?")
  if summary.running then title = title .. ("  |cff5cc47a(%s)|r"):format(L.RUNNING) end
  frame.detailTitle:SetText(title)
  local zones = #summary.zones > 0 and table.concat(summary.zones, ", ") or L.UNKNOWN_ZONE
  local levelNow = summary.running and levelProgress(UnitLevel("player"), UnitXP("player"), UnitXPMax("player"))
    or levelProgress(session.levelStop, session.xpStop, session.xpMaxStop)
  frame.detailSub:SetText(L.DETAIL_SUB:format(zones, LZ.formatDuration(summary.seconds),
    levelProgress(session.level, session.xp, session.xpMax), levelNow))
  if detailIndex > 1 then frame.prevButton:Enable() else frame.prevButton:Disable() end
  if detailIndex < #sessions then frame.nextButton:Enable() else frame.nextButton:Disable() end
  if session == LZ.session then frame.deleteButton:Disable() else frame.deleteButton:Enable() end

  -- tiles
  local tiles = frame.tiles
  setTile(tiles[1], money(t.total), L.TILE_TOTAL_SUB)
  setTile(tiles[2], money(t.totalPerHour), L.TILE_PER_HOUR_SUB)
  setTile(tiles[3], money(t.copper), t.questCopper > 0 and L.TILE_GOLD_QUESTS:format(LZ.formatMoney(t.questCopper))
    or L.TILE_GOLD_LOOTED)
  setTile(tiles[4], money(t.itemValue), L.TILE_ITEMS_SUB:format(LZ.formatNumber(t.items), LZ.priceSourceName()))
  setTile(tiles[5], LZ.formatNumber(t.xp), t.xpPerHour and L.PER_HOUR_VALUE:format(LZ.formatNumber(t.xpPerHour)) or "")
  setTile(tiles[6], LZ.formatNumber(t.kills), L.TILE_KILLS_SUB:format(t.ownKills))
end

renderDetail = function()
  detailIndex = detailSession and LZ.indexOf(detailSession)
  local session = detailIndex and detailSession
  if not session then
    view = "list"
    LZ.refreshWindow()
    return
  end
  local summary = summaryOf(session)
  local t = summary.totals
  renderDetailTop(session, summary)

  local canvas = frame.detailCanvas
  canvas:reset()

  -- mobs
  canvas:heading(L.HEADING_MOBS:format(#summary.mobs))
  if #summary.mobs > 0 then
    canvas:add(MOB_COLUMNS, { L.COL_MOB, L.COL_KILLS, L.COL_OWN, L.COL_LOOTED, L.COL_SKINNED, L.COL_XP_KILL, L.COL_GOLD,
      L.COL_ITEMS },
      { font = "GameFontNormalSmall", color = GOLD })
  end
  for n, row in ipairs(summary.mobs) do
    local open = expanded[row.key]
    local hasDrops = #row.drops > 0
    local marker = hasDrops and (open and "|cffffd100-|r " or "|cffffd100+|r ") or "   "
    canvas:add(MOB_COLUMNS, {
      marker .. mobName(row), count(row.kills), count(row.ownKills), count(row.lootWindows), count(row.skins),
      row.xpPerKill and LZ.formatNumber(row.xpPerKill) or "|cff7f7f7f-|r", money(row.copper), money(row.itemValue),
    }, {
      stripe = n % 2 == 0,
      onClick = hasDrops and function() toggle(row.key) end or nil,
      onEnter = textTooltip(row.name or L.UNKNOWN_MOB,
        L.MOB_ID:format(row.npcId, LZ.formatLevel(row.level)),
        row.skinsForeign > 0 and L.SKINNED_FOREIGN:format(row.skinsForeign) or nil,
        hasDrops and L.CLICK_DROPS or nil),
    })
    if open then addDrops(canvas, row.drops) end
  end

  -- gathering and other sources
  if #summary.nodes > 0 then
    canvas:heading(L.HEADING_SOURCES:format(#summary.nodes))
    canvas:add(NODE_COLUMNS, { L.COL_SOURCE, L.COL_NODES, L.COL_LOOTED, L.COL_ITEMS, L.COL_GOLD, L.COL_VALUE },
      { font = "GameFontNormalSmall", color = GOLD })
    for n, row in ipairs(summary.nodes) do
      local open = expanded[row.key]
      local hasDrops = #row.drops > 0
      local marker = hasDrops and (open and "|cffffd100-|r " or "|cffffd100+|r ") or "   "
      -- fishing and opened items have no nodes: every loot window is one catch or one item
      local nodes = (row.kind == "fish" or row.kind == "item") and 0 or row.nodes
      canvas:add(NODE_COLUMNS, {
        marker .. sourceName(row, session), count(nodes), count(row.gathers), count(row.items), money(row.copper),
        money(row.itemValue),
      }, {
        stripe = n % 2 == 0,
        onClick = hasDrops and function() toggle(row.key) end or nil,
        onEnter = sourceTooltip(row, session, hasDrops),
      })
      if open then addDrops(canvas, row.drops) end
    end
  end

  -- items
  canvas:heading(L.HEADING_ITEMS:format(#summary.items))
  if #summary.items > 0 then
    canvas:add(ITEM_COLUMNS, { L.COL_ITEM, L.COL_COUNT, L.COL_EACH, L.COL_VALUE, L.COL_FROM },
      { font = "GameFontNormalSmall", color = GOLD })
  end
  for n, row in ipairs(summary.items) do
    local from = {}
    for i, kind in ipairs(row.kinds) do from[i] = kindName(kind) end
    canvas:add(ITEM_COLUMNS, {
      itemText(row.itemId),
      row.opened > 0 and L.COUNT_OPENED:format(LZ.formatNumber(row.count), LZ.formatNumber(row.opened))
        or LZ.formatNumber(row.count),
      money(row.unitValue), money(row.value), table.concat(from, ", "),
    }, { stripe = n % 2 == 0, onEnter = itemTooltip(row.itemId) })
  end

  -- notes
  canvas:space(8)
  if t.pendingItems > 0 then canvas:note(L.NOTE_PENDING:format(t.pendingItems)) end
  if t.unpricedItems > 0 then
    canvas:note(L.NOTE_UNPRICED:format(t.unpricedItems))
  end
  if t.openedItems > 0 then
    canvas:note(L.NOTE_OPENED:format(t.openedItems, LZ.formatMoney(t.openedValue)))
  end
  if t.quests > 0 then canvas:note(L.NOTE_QUESTS:format(t.quests)) end
  local reports = {}
  for _, by in ipairs({ "self", "pet", "group", "died", "seen", "xp", "loot" }) do
    if summary.killsBy[by] then reports[#reports + 1] = ("%s %d"):format(L["BY_" .. by:upper()], summary.killsBy[by]) end
  end
  if #reports > 0 then canvas:note(L.NOTE_REPORTS:format(table.concat(reports, ", "))) end
  canvas:finish()
end

-- Small cogwheel button right of a title text; opens the settings window.
function LZ.cogButton(parent, title)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(16, 16)
  button:SetPoint("LEFT", title, "RIGHT", 8, 0)
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  local ok = icon.SetAtlas and pcall(icon.SetAtlas, icon, "OptionsIcon-Brown", false)
  if not ok or not (icon:GetTexture() or (icon.GetAtlas and icon:GetAtlas())) then
    icon:SetTexture("Interface\\Buttons\\UI-OptionsButton") -- older clients' cogwheel
  end
  icon:SetAlpha(0.8)
  button:SetScript("OnEnter", function(self)
    icon:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(L.SETTINGS, 1, 0.82, 0)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function()
    icon:SetAlpha(0.8)
    hideTooltip()
  end)
  button:SetScript("OnClick", function() LZ.toggleSettings() end)
  return button
end

-- Deleting -------------------------------------------------------------------------

-- Asks before a session is deleted (it cannot be undone); afterwards the list is shown.
confirmDelete = function(session)
  local index = session and LZ.indexOf(session)
  if not index or session == LZ.session then return end
  StaticPopupDialogs.LOOTALYZER_DELETE_SESSION = {
    text = L.DELETE_CONFIRM,
    button1 = L.DELETE,
    button2 = L.CANCEL,
    OnAccept = function(_, data)
      if LZ.deleteSession(data) then LZ.showList() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    showAlert = true,
  }
  StaticPopup_Show("LOOTALYZER_DELETE_SESSION", ("#%d %s"):format(index, sessionDate(session)), nil, session)
end

-- Window --------------------------------------------------------------------------

local function savePosition()
  local point, _, relativePoint, x, y = frame:GetPoint()
  LZ.db.window = { point = point, relativePoint = relativePoint, x = x, y = y }
end

local function arrowButton(parent, direction)
  local button = CreateFrame("Button", nil, parent)
  button:SetSize(26, 26)
  local name = direction == "prev" and "PrevPage" or "NextPage"
  button:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "-Up")
  button:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "-Down")
  button:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. name .. "-Disabled")
  button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
  return button
end

local function makeTile(parent, index, label)
  local width = (CONTENT_WIDTH - 5 * 8) / 6
  local tile = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  tile:SetSize(width, 56)
  tile:SetPoint("TOPLEFT", parent, "TOPLEFT", (index - 1) * (width + 8), -58)
  if tile.SetBackdrop then
    tile:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    tile:SetBackdropColor(0, 0, 0, 0.35)
    tile:SetBackdropBorderColor(0.5, 0.4, 0.2, 0.6)
  end
  local title = tile:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  title:SetPoint("TOPLEFT", 8, -6)
  LZ.setText(title, label)
  tile.value = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  tile.value:SetPoint("TOPLEFT", 8, -22)
  tile.value:SetWidth(width - 12)
  tile.value:SetJustifyH("LEFT")
  tile.sub = tile:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  tile.sub:SetPoint("TOPLEFT", 8, -40)
  tile.sub:SetWidth(width - 12)
  tile.sub:SetJustifyH("LEFT")
  return tile
end

local itemEvents -- frame listening for item data while the window is open
local refreshPending
local ticker     -- the window's one-second clock while it is open

-- Session bar --------------------------------------------------------------------

local function renderBar()
  local session = LZ.session
  if session then
    local summary = summaryOf(session)
    local t = summary.totals
    frame.sessionButton:SetText(L.STOP_SESSION)
    frame.statusText:SetText(("|cff5cc47a%s|r   %s   %s   %s"):format(L.STATUS_RUNNING:format(runningIndex()),
      LZ.formatClock(summary.seconds), money(t.total), L.PER_HOUR_VALUE:format(money(t.totalPerHour))))
    frame.status:EnableMouse(true)
  else
    frame.sessionButton:SetText(L.START_SESSION)
    frame.statusText:SetText("|cff7f7f7f" .. L.NO_SESSION_RUNNING .. "|r")
    frame.status:EnableMouse(false)
  end
end

-- Start shows the new session; stop shows the stopped one with its final result.
local function startOrStop()
  if LZ.session then
    local index = runningIndex()
    LZ.stopSession()
    showDetail(index)
  else
    LZ.startSession()
    local index = runningIndex()
    if index then showDetail(index) end
  end
end

local function createBar(parent)
  local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  button:SetSize(110, 24)
  button:SetPoint("TOPLEFT", PAD, -42)
  button:SetScript("OnClick", function() startOrStop() end)
  frame.sessionButton = button

  local status = CreateFrame("Button", nil, parent)
  status:SetSize(CONTENT_WIDTH - 130, 24)
  status:SetPoint("LEFT", button, "RIGHT", 12, 0)
  local text = status:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  text:SetPoint("LEFT")
  text:SetJustifyH("LEFT")
  status:SetScript("OnClick", function()
    local index = runningIndex()
    if index then showDetail(index) end
  end)
  status:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L.STATUS_TOOLTIP, 1, 1, 1)
    GameTooltip:Show()
  end)
  status:SetScript("OnLeave", hideTooltip)
  frame.status, frame.statusText = status, text

  local line = parent:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(0.5, 0.4, 0.2, 0.6)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", PAD, -72)
  line:SetPoint("TOPRIGHT", -PAD, -72)
end

-- Every second: the running session's clock and rates move on. Its detail page is drawn again only
-- when its log changed; in the list only its row changes.
local function tick()
  if not frame:IsShown() then return end
  local running = runningIndex()
  local showsRunning = running and (view == "list" or detailIndex == running)
  if showsRunning and view == "detail" and liveChanged() then
    local offset = frame.detailCanvas.scroll:GetVerticalScroll()
    LZ.refreshWindow()
    frame.detailCanvas.scroll:SetVerticalScroll(offset)
    return
  end
  renderBar()
  if not showsRunning then return end
  local summary = summaryOf(LZ.session)
  if view == "detail" then
    renderDetailTop(LZ.session, summary)
  elseif runningRow then
    for i, text in ipairs(listTexts(running, LZ.session, summary)) do runningRow.cells[i]:SetText(text) end
  end
end

local function createWindow()
  frame = CreateFrame("Frame", "LootalyzerFrame", UIParent, "BackdropTemplate")
  frame:SetSize(WIDTH, HEIGHT)
  local saved = LZ.db.window
  if saved and saved.point then
    frame:SetPoint(saved.point, UIParent, saved.relativePoint or saved.point, saved.x or 0, saved.y or 0)
  else
    frame:SetPoint("CENTER", 0, 10)
  end
  frame:SetFrameStrata("HIGH")
  frame:SetToplevel(true)
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    savePosition()
  end)
  if frame.SetBackdrop then
    frame:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 32, edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
  end
  frame:Hide()
  tinsert(UISpecialFrames, "LootalyzerFrame") -- ESC closes the window

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", 0, -18)
  title:SetText("Lootalyzer")

  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)

  frame.settingsButton = LZ.cogButton(frame, title)

  -- small view: closes this window and shows the small one
  local shrink = CreateFrame("Button", nil, frame)
  shrink:SetSize(26, 26)
  shrink:SetPoint("RIGHT", close, "LEFT", 2, 0)
  shrink:SetNormalTexture("Interface\\Buttons\\UI-Panel-SmallerButton-Up")
  shrink:SetPushedTexture("Interface\\Buttons\\UI-Panel-SmallerButton-Down")
  shrink:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
  shrink:SetScript("OnClick", function()
    frame:Hide()
    LZ.openMini()
  end)
  shrink:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(L.SMALL_VIEW, 1, 1, 1)
    GameTooltip:Show()
  end)
  shrink:SetScript("OnLeave", hideTooltip)
  frame.shrinkButton = shrink
  createBar(frame)

  local content = CreateFrame("Frame", nil, frame)
  content:SetPoint("TOPLEFT", PAD, -82)
  content:SetPoint("BOTTOMRIGHT", -PAD, PAD)

  -- list page
  local list = CreateFrame("Frame", nil, content)
  list:SetAllPoints()
  local header = makeHeader(list, LIST_COLUMNS, LIST_TITLES)
  header:SetPoint("TOPLEFT", 0, 0)
  frame.listCanvas = newCanvas(list)
  frame.listCanvas.scroll:SetPoint("TOPLEFT", 0, -ROW_HEIGHT - 4)
  frame.listCanvas.scroll:SetPoint("BOTTOMRIGHT", -28, 0)
  frame.listPage = list

  -- detail page
  local detail = CreateFrame("Frame", nil, content)
  detail:SetAllPoints()
  local back = CreateFrame("Button", nil, detail, "UIPanelButtonTemplate")
  back:SetSize(96, 24)
  back:SetPoint("TOPLEFT", 0, 0)
  LZ.setText(back, "SESSIONS")
  back:SetScript("OnClick", function() LZ.showList() end)
  frame.backButton = back

  frame.nextButton = arrowButton(detail, "next")
  frame.nextButton:SetPoint("TOPRIGHT", 0, 0)
  frame.nextButton:SetScript("OnClick", function() showDetail(detailIndex + 1) end)
  frame.prevButton = arrowButton(detail, "prev")
  frame.prevButton:SetPoint("RIGHT", frame.nextButton, "LEFT", -4, 0)
  frame.prevButton:SetScript("OnClick", function() showDetail(detailIndex - 1) end)

  -- delete: asks first, the running session cannot be deleted
  local delete = CreateFrame("Button", nil, detail, "UIPanelButtonTemplate")
  delete:SetSize(90, 22)
  delete:SetPoint("RIGHT", frame.prevButton, "LEFT", -10, 0)
  LZ.setText(delete, "DELETE")
  delete:SetScript("OnClick", function() confirmDelete(detailSession) end)
  delete:SetMotionScriptsWhileDisabled(true)
  delete:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(detailSession == LZ.session and L.DELETE_RUNNING or L.DELETE_TOOLTIP, 1, 1, 1)
    GameTooltip:Show()
  end)
  delete:SetScript("OnLeave", hideTooltip)
  frame.deleteButton = delete

  frame.detailTitle = detail:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.detailTitle:SetPoint("TOPLEFT", back, "TOPRIGHT", 12, -5)
  frame.detailSub = detail:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.detailSub:SetPoint("TOPLEFT", 0, -34)

  frame.tiles = {}
  for i, label in ipairs({ "TILE_TOTAL", "TILE_PER_HOUR", "TILE_GOLD", "TILE_ITEMS", "TILE_XP", "TILE_KILLS" }) do
    frame.tiles[i] = makeTile(detail, i, label)
  end

  frame.detailCanvas = newCanvas(detail)
  frame.detailCanvas.scroll:SetPoint("TOPLEFT", 0, -122)
  frame.detailCanvas.scroll:SetPoint("BOTTOMRIGHT", -28, 0)
  frame.detailPage = detail

  -- items the client loads later: show them once they arrive (a short pause collects several)
  itemEvents = CreateFrame("Frame")
  itemEvents:SetScript("OnEvent", LZ.protect("item refresh", function()
    if refreshPending then return end
    refreshPending = true
    C_Timer.After(0.3, function()
      refreshPending = false
      if frame:IsShown() then LZ.call("item refresh", LZ.refreshWindow) end
    end)
  end))
  frame:SetScript("OnShow", function()
    itemEvents:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    if not ticker and C_Timer and C_Timer.NewTicker then ticker = C_Timer.NewTicker(1, LZ.protect("window clock", tick)) end
  end)
  frame:SetScript("OnHide", function()
    itemEvents:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    if ticker then ticker:Cancel() end
    ticker = nil
    hideTooltip()
  end)
end

-- Draws the bar and the current page again (with the data of this moment, prices included).
function LZ.refreshWindow()
  if not frame then return end
  live = {}
  renderBar()
  if view == "detail" then
    frame.listPage:Hide()
    frame.detailPage:Show()
    renderDetail()
  else
    frame.detailPage:Hide()
    frame.listPage:Show()
    renderList()
  end
end

function LZ.showList()
  view = "list"
  LZ.refreshWindow()
end

showDetail = function(index)
  local session = LZ.db.sessions[index]
  if not session then return end
  if session ~= detailSession then expanded = {} end
  view, detailIndex, detailSession = "detail", index, session
  LZ.refreshWindow()
  frame.detailCanvas.scroll:SetVerticalScroll(0)
end
LZ.showDetail = showDetail

function LZ.openWindow()
  if not frame then createWindow() end
  frame:Show()
  LZ.refreshWindow()
end

-- A session was started, stopped or deleted (also by /lz): draw the open window again.
function LZ.sessionsChanged()
  if frame and frame:IsShown() then LZ.refreshWindow() end
  if LZ.refreshMini then LZ.refreshMini() end
end

-- Opens the large window on the running session (or the list if none runs).
function LZ.openRunning()
  LZ.openWindow()
  local index = runningIndex()
  if index then showDetail(index) else LZ.showList() end
end

function LZ.toggleWindow()
  if frame and frame:IsShown() then
    frame:Hide()
  else
    LZ.openWindow()
  end
end

-- Minimap button --------------------------------------------------------------------
--
-- Left click opens/closes the window, right click the settings; dragging moves the button around
-- the minimap (angle saved in LootalyzerDB.minimapAngle).

local function placeMinimapButton(button)
  local angle = math.rad(LZ.db.minimapAngle or 200)
  local radius = math.max(Minimap:GetWidth() or 140, Minimap:GetHeight() or 140) / 2 + 8
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function createMinimapButton()
  if not Minimap or LZ.minimapButton then return end
  local button = CreateFrame("Button", "LootalyzerMinimapButton", Minimap)
  button:SetSize(31, 31)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel((Minimap:GetFrameLevel() or 0) + 8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local background = button:CreateTexture(nil, "BACKGROUND")
  background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  background:SetSize(20, 20)
  background:SetPoint("CENTER")
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON)
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER")
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  local border = button:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(54, 54)
  border:SetPoint("TOPLEFT")

  button:SetScript("OnClick", function(_, mouseButton)
    if mouseButton == "RightButton" then LZ.toggleSettings() else LZ.toggleWindow() end
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Lootalyzer", 1, 0.82, 0)
    GameTooltip:AddLine(L.MINIMAP_CLICK, 1, 1, 1)
    GameTooltip:AddLine(L.MINIMAP_RIGHT, 1, 1, 1)
    GameTooltip:AddLine(L.MINIMAP_DRAG, 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", hideTooltip)
  button:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      if not mx then return end
      local x, y = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      LZ.db.minimapAngle = math.deg(math.atan2(y / scale - my, x / scale - mx))
      placeMinimapButton(self)
    end)
  end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

  placeMinimapButton(button)
  LZ.minimapButton = button
end

local loginEvents = CreateFrame("Frame")
loginEvents:RegisterEvent("PLAYER_LOGIN")
loginEvents:SetScript("OnEvent", LZ.protect("minimap button", createMinimapButton))
