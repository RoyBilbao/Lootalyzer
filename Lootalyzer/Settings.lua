-- The settings window: opened by the cogwheel next to the window title, a right click on the minimap
-- button or /lz settings. Changes apply at once (the main window is drawn again) and are stored in
-- LootalyzerDB.settings.

local _, LZ = ...

local WIDTH, HEIGHT = 400, 300
local PAD = 22
local OPTION_HEIGHT = 48

local GOLD = { 1, 0.82, 0 }
local GREY = { 0.6, 0.6, 0.6 }

-- auction = true: needs auction house prices (disabled without them)
local PRICE_OPTIONS = {
  { value = "best", label = "Best (default)",
    text = "The highest price known: vendor or auction house (after the 5% cut).\nWithout auction house prices this is the vendor price." },
  { value = "auction", label = "Auction house price", auction = true,
    text = "The last price seen on the auction house (Auctionator scans) after\nthe 5% cut; the vendor price where none is known." },
  { value = "vendor", label = "Vendor price", text = "What a vendor pays for the item." },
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
  if hasAuction then
    panel.priceNote:SetText("Auction house prices come from Auctionator. Scan the auction house there to update them.")
  else
    panel.priceNote:SetText("Auctionator is not loaded: only vendor prices are known.")
  end
end

local function choosePriceSource(value)
  LZ.db.settings.priceSource = value
  render()
  LZ.refreshWindow()
end

local function text(parent, font, color, width)
  local fontString = parent:CreateFontString(nil, "OVERLAY", font)
  fontString:SetJustifyH("LEFT")
  if width then fontString:SetWidth(width) end
  if color then fontString:SetTextColor(color[1], color[2], color[3]) end
  return fontString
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
  title:SetText("Lootalyzer Settings")

  local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)

  -- item value
  local heading = text(panel, "GameFontNormal", GOLD)
  heading:SetPoint("TOPLEFT", PAD, -52)
  heading:SetText("Item value")
  local intro = text(panel, "GameFontHighlightSmall", nil, WIDTH - 2 * PAD)
  intro:SetPoint("TOPLEFT", PAD, -72)
  intro:SetText("How looted items are valued in totals, per hour values and tables.")

  panel.radios = {}
  for i, option in ipairs(PRICE_OPTIONS) do
    local y = -96 - (i - 1) * OPTION_HEIGHT
    local radio = CreateFrame("CheckButton", nil, panel, "UIRadioButtonTemplate")
    radio:SetSize(16, 16)
    radio:SetPoint("TOPLEFT", PAD, y)
    radio:SetHitRectInsets(0, -(WIDTH - 2 * PAD - 24), 0, 0) -- the label is clickable too
    radio.option = option
    radio.label = text(panel, "GameFontHighlight")
    radio.label:SetPoint("LEFT", radio, "RIGHT", 6, 0)
    radio.label:SetText(option.label)
    local description = text(panel, "GameFontHighlightSmall", GREY, WIDTH - 2 * PAD - 22)
    description:SetPoint("TOPLEFT", PAD + 22, y - 18)
    description:SetText(option.text)
    radio:SetScript("OnClick", function() choosePriceSource(option.value) end)
    panel.radios[i] = radio
  end

  panel.priceNote = text(panel, "GameFontDisableSmall", nil, WIDTH - 2 * PAD)
  panel.priceNote:SetPoint("TOPLEFT", PAD, -96 - #PRICE_OPTIONS * OPTION_HEIGHT - 6)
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
