-- The settings window: opened by the cogwheel next to the window title, a right click on the minimap
-- button or /lz settings. Changes apply at once (the main window is drawn again) and are stored in
-- LootalyzerDB.settings.

local _, LZ = ...
local L = LZ.L

local WIDTH, HEIGHT = 420, 450
local PAD = 22
local OPTION_HEIGHT = 48   -- option with a description below
local LANGUAGE_HEIGHT = 24 -- option without a description

local GOLD = { 1, 0.82, 0 }
local GREY = { 0.6, 0.6, 0.6 }

-- auction = true: needs auction house prices (disabled without them); texts are keys (Locale.lua)
local PRICE_OPTIONS = {
  { value = "best", label = "OPTION_BEST", text = "OPTION_BEST_TEXT" },
  { value = "auction", label = "OPTION_AUCTION", text = "OPTION_AUCTION_TEXT", auction = true },
  { value = "vendor", label = "OPTION_VENDOR", text = "OPTION_VENDOR_TEXT" },
}

local panel -- created on first use

local function render()
  local chosen = LZ.chosenPriceSource()
  local hasAuction = LZ.hasAuctionPrices()
  for _, radio in ipairs(panel.radios) do
    local option = radio.option
    local usable = hasAuction or not option.auction
    radio:SetChecked(option.value == chosen)
    if usable then radio:Enable() else radio:Disable() end
    local shade = usable and 1 or 0.5
    radio.label:SetTextColor(shade, shade, shade)
  end
  panel.priceNote:SetText(hasAuction and L.NOTE_AUCTIONATOR or L.NOTE_NO_AUCTIONATOR)

  local language = LZ.chosenLanguage() or "client"
  for _, radio in ipairs(panel.languageRadios) do radio:SetChecked(radio.option.value == language) end
end

local function choosePriceSource(value)
  LZ.db.settings.priceSource = value
  render()
  LZ.refreshWindow()
end

local function chooseLanguage(value)
  LZ.setLanguage(value ~= "client" and value or nil)
end

local function text(parent, font, color, width)
  local fontString = parent:CreateFontString(nil, "OVERLAY", font)
  fontString:SetJustifyH("LEFT")
  if width then fontString:SetWidth(width) end
  if color then fontString:SetTextColor(color[1], color[2], color[3]) end
  return fontString
end

-- A radio button with its label (key, format arguments) and an optional description below.
local function radioButton(y, option, onClick, label, ...)
  local radio = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
  radio:SetSize(16, 16)
  radio:SetPoint("TOPLEFT", PAD, y)
  radio:SetHitRectInsets(0, -(WIDTH - 2 * PAD - 24), 0, 0) -- the label is clickable too
  radio.option = option
  radio.label = text(panel, "GameFontHighlight")
  radio.label:SetPoint("LEFT", radio, "RIGHT", 6, 0)
  LZ.setText(radio.label, label, ...)
  if option.text then
    local description = text(panel, "GameFontHighlightSmall", GREY, WIDTH - 2 * PAD - 22)
    description:SetPoint("TOPLEFT", PAD + 22, y - 18)
    LZ.setText(description, option.text)
  end
  radio:SetScript("OnClick", function() onClick(option.value) end)
  return radio
end

-- A section heading with an introduction; returns the y of the first option.
local function section(y, heading, intro, introLines)
  local title = text(panel, "GameFontNormal", GOLD)
  title:SetPoint("TOPLEFT", PAD, y)
  LZ.setText(title, heading)
  local line = text(panel, "GameFontHighlightSmall", nil, WIDTH - 2 * PAD)
  line:SetPoint("TOPLEFT", PAD, y - 20)
  LZ.setText(line, intro)
  return y - 24 - introLines * 14
end

local function createPanel()
  panel = CreateFrame("Frame", "LootalyzerSettingsFrame", UIParent, "BackdropTemplate")
  panel:SetSize(WIDTH, HEIGHT)
  panel:SetPoint("CENTER", 0, 40)
  panel:SetFrameStrata("DIALOG") -- above the main window
  panel:SetToplevel(true)
  panel:SetClampedToScreen(true)
  panel:SetMovable(true)
  panel:EnableMouse(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", panel.StartMoving)
  panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
  if panel.SetBackdrop then
    panel:SetBackdrop({
      bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 32, edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
  end
  panel:Hide()
  tinsert(UISpecialFrames, "LootalyzerSettingsFrame") -- ESC closes the window

  local title = text(panel, "GameFontNormalLarge")
  title:SetPoint("TOP", 0, -18)
  LZ.setText(title, "SETTINGS_TITLE")

  local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)

  -- item value
  local y = section(-52, "ITEM_VALUE", "ITEM_VALUE_INTRO", 1)
  panel.radios = {}
  for i, option in ipairs(PRICE_OPTIONS) do
    panel.radios[i] = radioButton(y, option, choosePriceSource, option.label)
    y = y - OPTION_HEIGHT
  end
  panel.priceNote = text(panel, "GameFontDisableSmall", nil, WIDTH - 2 * PAD)
  panel.priceNote:SetPoint("TOPLEFT", PAD, y - 6)

  -- language: the game client's (default) or one Lootalyzer knows
  y = section(y - 50, "LANGUAGE", "LANGUAGE_INTRO", 2)
  panel.languageRadios = {
    radioButton(y, { value = "client" }, chooseLanguage, "LANGUAGE_CLIENT", L["LANGUAGE_" .. LZ.clientLanguage()]),
  }
  for _, language in ipairs(LZ.LANGUAGES) do
    y = y - LANGUAGE_HEIGHT
    panel.languageRadios[#panel.languageRadios + 1] =
      radioButton(y, { value = language }, chooseLanguage, "LANGUAGE_" .. language)
  end
end

-- Draws the settings again if they are open (the language may have changed).
function LZ.refreshSettings()
  if panel and panel:IsShown() then render() end
end

-- Opens the settings window with the current state (Auctionator may have been loaded or updated since).
function LZ.openSettings()
  if not panel then createPanel() end
  panel:Show()
  render()
end

function LZ.toggleSettings()
  if panel and panel:IsShown() then
    panel:Hide()
  else
    LZ.openSettings()
  end
end
