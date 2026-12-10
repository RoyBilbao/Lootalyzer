-- The small window: the running session at a glance (clock, total value, per hour, kills, XP per hour)
-- with start/stop, opened by the arrow of the large window. Its arrow goes back to the large window on
-- the running session. It stays open while playing (no ESC); position and whether it is open are kept
-- in LootalyzerDB.mini. Every second the clock moves on; the session is evaluated again only when its
-- log changed (shared with the large window, see LZ.liveSummary).

local _, LZ = ...
local L = LZ.L

local WIDTH, HEIGHT = 230, 112

local mini   -- the window (created on first use)
local ticker -- one-second clock while it is open

local function hideTooltip() GameTooltip:Hide() end

local function money(copper) return LZ.formatMoney(copper or 0) end

local function render()
  local summary = LZ.liveSummary()
  if summary then
    local t = summary.totals
    mini.title:SetText(("|cff5cc47a%s|r"):format(L.STATUS_RUNNING:format(LZ.indexOf(LZ.session))))
    mini.line1:SetText(("%s   %s"):format(LZ.formatClock(summary.seconds), money(t.total)))
    mini.line2:SetText(L.PER_HOUR_VALUE:format(money(t.totalPerHour)))
    mini.line3:SetText(L.MINI_STATS:format(LZ.formatNumber(t.kills),
      t.xpPerHour and LZ.formatNumber(t.xpPerHour) or "-"))
    mini.button:SetText(L.STOP_SESSION)
  else
    mini.title:SetText("Lootalyzer")
    mini.line1:SetText("|cff7f7f7f" .. L.NO_SESSION_RUNNING .. "|r")
    mini.line2:SetText("")
    mini.line3:SetText("")
    mini.button:SetText(L.START_SESSION)
  end
end

local function savePosition()
  local point, _, relativePoint, x, y = mini:GetPoint()
  LZ.db.mini.point, LZ.db.mini.relativePoint, LZ.db.mini.x, LZ.db.mini.y = point, relativePoint, x, y
end

local function iconButton(normal, pushed, tooltip, onClick)
  local button = CreateFrame("Button", nil, mini)
  button:SetSize(22, 22)
  button:SetNormalTexture(normal)
  button:SetPushedTexture(pushed)
  button:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
  button:SetScript("OnClick", onClick)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(L[tooltip], 1, 1, 1)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", hideTooltip)
  return button
end

local function line(font, y)
  local text = mini:CreateFontString(nil, "OVERLAY", font)
  text:SetPoint("TOPLEFT", 12, y)
  text:SetWidth(WIDTH - 24)
  text:SetJustifyH("LEFT")
  return text
end

local function createMini()
  local saved = LZ.db.mini
  mini = CreateFrame("Frame", "LootalyzerMiniFrame", UIParent, "BackdropTemplate")
  mini:SetSize(WIDTH, HEIGHT)
  if saved.point then
    mini:SetPoint(saved.point, UIParent, saved.relativePoint or saved.point, saved.x or 0, saved.y or 0)
  else
    mini:SetPoint("TOPRIGHT", -220, -220)
  end
  mini:SetFrameStrata("MEDIUM")
  mini:SetClampedToScreen(true)
  mini:SetMovable(true)
  mini:EnableMouse(true)
  mini:RegisterForDrag("LeftButton")
  mini:SetScript("OnDragStart", mini.StartMoving)
  mini:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    savePosition()
  end)
  if mini.SetBackdrop then
    mini:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 16,
      insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
  end
  mini:Hide()

  mini.title = line("GameFontNormal", -10)
  mini.line1 = line("GameFontHighlight", -30)
  mini.line2 = line("GameFontHighlightSmall", -48)
  mini.line3 = line("GameFontHighlightSmall", -62)

  local close = iconButton("Interface\\Buttons\\UI-Panel-MinimizeButton-Up",
    "Interface\\Buttons\\UI-Panel-MinimizeButton-Down", "CLOSE", function() LZ.closeMini() end)
  close:SetPoint("TOPRIGHT", -2, -2)
  mini.closeButton = close

  local enlarge = iconButton("Interface\\Buttons\\UI-Panel-BiggerButton-Up",
    "Interface\\Buttons\\UI-Panel-BiggerButton-Down", "LARGE_VIEW", function()
      LZ.closeMini()
      LZ.openRunning()
    end)
  enlarge:SetPoint("RIGHT", close, "LEFT", 2, 0)
  mini.enlargeButton = enlarge

  local button = CreateFrame("Button", nil, mini, "UIPanelButtonTemplate")
  button:SetSize(WIDTH - 24, 22)
  button:SetPoint("BOTTOMLEFT", 12, 8)
  button:SetScript("OnClick", function()
    if LZ.session then LZ.stopSession() else LZ.startSession() end
    render()
  end)
  mini.button = button

  mini:SetScript("OnShow", function()
    if not ticker and C_Timer and C_Timer.NewTicker then
      ticker = C_Timer.NewTicker(1, LZ.protect("small window clock", render))
    end
  end)
  mini:SetScript("OnHide", function()
    if ticker then ticker:Cancel() end
    ticker = nil
  end)
end

function LZ.openMini()
  if not mini then createMini() end
  LZ.db.mini.shown = true
  mini:Show()
  render()
end

function LZ.closeMini()
  LZ.db.mini.shown = false
  if mini then mini:Hide() end
end

-- Draws the small window again if it is open (a session was started, stopped or deleted).
function LZ.refreshMini()
  if mini and mini:IsShown() then render() end
end

-- The small window comes back after /reload or login if it was open.
local loginEvents = CreateFrame("Frame")
loginEvents:RegisterEvent("PLAYER_LOGIN")
loginEvents:SetScript("OnEvent", LZ.protect("small window", function()
  if LZ.db.mini.shown then LZ.openMini() end
end))
