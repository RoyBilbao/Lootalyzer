-- Settings window and the price source of item values (vendor, auction house via Auctionator, best).
local W = dofile(TEST_DIR .. "/wow.lua")
local F = dofile(TEST_DIR .. "/fixtures.lua")
local check = W.check

-- Item values of the farm session (fixtures.lua) by price source:
--   vendor:  silk 2x150, fang 50, thick leather 75, wool 4x33, heavy leather 60, iron 3x150 = 1067; heart 0
-- auction house prices count after the 5% cut: silk 400 -> 380, wool 20 -> 19, heart 25 -> 23
--   auction: silk 2x380, wool 4x19, heart 23 (others have no auction price: vendor)          = 1494
--   best:    silk 2x380, wool 4x33 (vendor is higher), heart 23                                = 1550
local AUCTION = { [4306] = 400, [2592] = 20, [3164] = 25 }
local AGE = { [4306] = 2 }

-- Auctionator's API as far as Lootalyzer uses it; nil = not loaded
local calls
local function auctionator(prices)
  calls = {}
  if not prices then
    Auctionator = nil
    return
  end
  Auctionator = { API = { v1 = {
    GetAuctionPriceByItemID = function(caller, itemId)
      calls[#calls + 1] = caller
      if type(caller) ~= "string" or caller == "" then error("Invalid callerID") end
      if itemId == 666 then error("broken database") end
      return prices[itemId]
    end,
    GetAuctionAgeByItemID = function(_, itemId) return AGE[itemId] end,
  } } }
end

local function start(settings)
  return W.start({ locale = "enUS", settings = settings, sessions = { F.farmSession() } })
end

local function openDetail(LZ)
  W.slash("show")
  LZ.showDetail(1)
end

local function radio(value)
  for _, r in ipairs(LootalyzerSettingsFrame.radios) do
    if r.option.value == value then return r end
  end
end

W.test("default: best price", function()
  auctionator(AUCTION)
  local LZ = start(nil)
  check("settings table", type(LZ.db.settings) == "table")
  check("chosen", LZ.chosenPriceSource() == "best" and LZ.priceSource() == "best")
  check("total", LZ.summarize(LZ.db.sessions[1]).totals.itemValue == 1550)
end)

W.test("default without Auctionator: vendor prices", function()
  auctionator(nil)
  local LZ = start(nil)
  check("chosen", LZ.chosenPriceSource() == "best" and LZ.priceSource() == "vendor")
  local value, source = LZ.itemValue(4306)
  check("silk", value == 150 and source == "vendor", tostring(value))
  check("total", LZ.summarize(LZ.db.sessions[1]).totals.itemValue == 1067)
end)

W.test("vendor prices only, also with Auctionator", function()
  auctionator(AUCTION)
  local LZ = start({ priceSource = "vendor" })
  local value, source = LZ.itemValue(4306)
  check("silk", value == 150 and source == "vendor", tostring(value))
  check("total", LZ.summarize(LZ.db.sessions[1]).totals.itemValue == 1067)
end)

W.test("auction house prices, vendor price where none is known", function()
  auctionator(AUCTION)
  local LZ = start({ priceSource = "auction" })
  local value, source = LZ.itemValue(4306)
  check("silk from the auction house", value == 380 and source == "auction")
  value, source = LZ.itemValue(2592)
  check("wool: auction even if lower", value == 19 and source == "auction")
  value, source = LZ.itemValue(5637)
  check("fang: vendor fallback", value == 50 and source == "vendor")
  value, source = LZ.itemValue(3164)
  check("heart: only an auction price", value == 23 and source == "auction")
  local t = LZ.summarize(LZ.db.sessions[1]).totals
  check("total", t.itemValue == 1494, tostring(t.itemValue))
  check("no unpriced item left", t.unpricedItems == 0)
  check("caller id", calls[1] == "Lootalyzer")
end)

W.test("best of both", function()
  auctionator(AUCTION)
  local LZ = start({ priceSource = "best" })
  check("silk: auction higher", LZ.itemValue(4306) == 380)
  check("wool: vendor higher", LZ.itemValue(2592) == 33)
  check("total", LZ.summarize(LZ.db.sessions[1]).totals.itemValue == 1550)
end)

W.test("without Auctionator: vendor prices, setting kept", function()
  auctionator(nil)
  local LZ = start({ priceSource = "auction" })
  check("effective", LZ.priceSource() == "vendor" and LZ.chosenPriceSource() == "auction")
  check("total", LZ.summarize(LZ.db.sessions[1]).totals.itemValue == 1067)
  W.slash("settings")
  check("note", W.shows("Auctionator is not loaded", LootalyzerSettingsFrame))
  check("auction option disabled", not radio("auction"):IsEnabled())
  check("best and vendor usable", radio("best"):IsEnabled() and radio("vendor"):IsEnabled())
  radio("auction"):Click()
  check("disabled option not chosen", LZ.db.settings.priceSource == "auction")
  radio("best"):Click()
  check("best chosen", LZ.db.settings.priceSource == "best" and radio("best"):GetChecked())
  check("best is the vendor price", LZ.summarize(LZ.db.sessions[1]).totals.itemValue == 1067)
end)

W.test("an Auctionator error counts as no price", function()
  auctionator(AUCTION)
  local LZ = start({ priceSource = "auction" })
  W.items[666] = { name = "Odd Item", quality = 1, sellPrice = 7, icon = 1 }
  local value, source = LZ.itemValue(666)
  W.items[666] = nil
  check("vendor price", value == 7 and source == "vendor")
end)

W.test("cogwheel, minimap right click and /lz settings open the settings", function()
  auctionator(AUCTION)
  start(nil)
  W.slash("show")
  check("cogwheel", LootalyzerFrame.settingsButton ~= nil)
  LootalyzerFrame.settingsButton:Click()
  check("open by cogwheel", LootalyzerSettingsFrame:IsShown())
  LootalyzerFrame.settingsButton:Click()
  check("closed by cogwheel", not LootalyzerSettingsFrame:IsShown())
  LootalyzerMinimapButton:Click("RightButton")
  check("open by right click", LootalyzerSettingsFrame:IsShown())
  check("main window stays open", LootalyzerFrame:IsShown())
  LootalyzerMinimapButton:Click("RightButton")
  check("closed by right click", not LootalyzerSettingsFrame:IsShown())
  W.slash("settings")
  check("open by /lz settings", LootalyzerSettingsFrame:IsShown())
  local found = false
  for _, name in ipairs(UISpecialFrames) do found = found or name == "LootalyzerSettingsFrame" end
  check("ESC closes it", found)
  LootalyzerMinimapButton:Click("LeftButton")
  check("left click still toggles the main window", not LootalyzerFrame:IsShown())
end)

W.test("choosing a price source redraws the open window", function()
  auctionator(AUCTION)
  local LZ = start({ priceSource = "vendor" })
  openDetail(LZ)
  check("vendor tile", W.shows("10s 67c") and W.shows("14 items (vendor)"))
  W.slash("settings")
  check("vendor checked", radio("vendor"):GetChecked() and not radio("auction"):GetChecked())
  check("auction note", W.shows("Auction house prices come from Auctionator", LootalyzerSettingsFrame))
  radio("auction"):Click()
  check("stored", LZ.db.settings.priceSource == "auction")
  check("only one checked", radio("auction"):GetChecked() and not radio("vendor"):GetChecked())
  check("auction tile", W.shows("14s 94c") and W.shows("14 items (auction house)"))
  radio("best"):Click()
  check("best tile", W.shows("15s 50c") and W.shows("14 items (best price)"))
end)

W.test("item tooltip shows both prices and the counted one", function()
  auctionator(AUCTION)
  local LZ = start({ priceSource = "best" })
  openDetail(LZ)
  local silk
  for _, r in ipairs(W.rowsWith("Silk Cloth")) do silk = r end
  silk.onEnter(silk)
  local text = W.plain(table.concat(GameTooltip.lines, "\n"))
  check("vendor", text:find("Vendor: 1s 50c each", 1, true) ~= nil, text)
  check("auction with age", text:find("Auction house: 4s each (2 days old)", 1, true) ~= nil, text)
  check("counted", text:find("Counted: 3s 80c (auction house, after the 5% cut)", 1, true) ~= nil, text)
end)

auctionator(nil)
