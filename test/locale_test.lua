-- Language of the window, the settings and the chat: client language, setting, switching, names.
local W = dofile(TEST_DIR .. "/wow.lua")
local F = dofile(TEST_DIR .. "/fixtures.lua")
local check = W.check

local function start(locale, settings, db)
  W.locale = locale
  db = db or {}
  db.locale, db.settings, db.sessions = locale, settings, db.sessions or { F.farmSession() }
  return W.start(db)
end

local function languageRadio(value)
  for _, r in ipairs(LootalyzerSettingsFrame.languageRadios) do
    if r.option.value == value then return r end
  end
end

W.test("both languages have the same texts with the same placeholders", function()
  local LZ = start("enUS")
  local function placeholders(text)
    local out = {}
    for conversion in text:gsub("%%%%", ""):gmatch("%%[%d%.]*(%a)") do out[#out + 1] = conversion end
    return table.concat(out)
  end
  for _, pair in ipairs({ { "enUS", "deDE" }, { "deDE", "enUS" } }) do
    for key, text in pairs(LZ.strings[pair[1]]) do
      local other = LZ.strings[pair[2]][key]
      check(pair[2] .. " has " .. key, other ~= nil)
      if other then
        check("placeholders of " .. key, placeholders(text) == placeholders(other), text .. " / " .. other)
      end
    end
  end
  W.locale = "enUS"
end)

W.test("English client: English", function()
  local LZ = start("enUS")
  check("language", LZ.language() == "enUS" and LZ.chosenLanguage() == nil)
  W.slash("show")
  check("window", W.shows("Total value") and LootalyzerFrame.sessionButton:GetText() == "Start session")
  W.slash("settings")
  check("client option", W.shows("Game client (English)", LootalyzerSettingsFrame) and languageRadio("client"):GetChecked())
end)

W.test("German client: German without a setting", function()
  local LZ = start("deDE")
  check("language", LZ.language() == "deDE")
  W.slash("show")
  check("list", W.shows("Gesamtwert") and LootalyzerFrame.sessionButton:GetText() == "Session starten"
    and W.shows("Keine Session läuft"))
  W.slash("start")
  check("chat", W.printed[#W.printed]:find("Session #2 gestartet.", 1, true) ~= nil, W.printed[#W.printed])
  LZ.showDetail(1)
  check("detail", W.shows("Gegenstände (") and W.shows("Sammeln und andere Quellen") and W.shows("Bergbau: Objekt 1735"))
  check("copper symbol", W.shows("31s 22k"))
  W.slash("settings")
  check("settings", W.shows("Sprache", LootalyzerSettingsFrame) and W.shows("Spielclient (Deutsch)", LootalyzerSettingsFrame))
  W.locale = "enUS"
end)

W.test("a client language Lootalyzer does not know: English", function()
  local LZ = start("frFR")
  check("language", LZ.language() == "enUS")
  W.slash("settings")
  check("client option", W.shows("Game client (English)", LootalyzerSettingsFrame))
  W.locale = "enUS"
end)

W.test("the setting wins over the client language", function()
  local LZ = start("deDE", { language = "enUS" })
  check("language", LZ.language() == "enUS")
  W.slash("show")
  check("English", W.shows("Total value") and not W.shows("Gesamtwert"))
  W.locale = "enUS"
end)

W.test("switching the language redraws open windows at once", function()
  local LZ = start("enUS")
  W.slash("show")
  LZ.showDetail(1)
  W.slash("settings")
  languageRadio("deDE"):Click()
  check("stored", LZ.db.settings.language == "deDE")
  check("checked", languageRadio("deDE"):GetChecked() and not languageRadio("client"):GetChecked())
  check("fixed labels", W.shows("Gesamt") and W.shows("Gegenstände") and not W.shows("Total value"))
  check("detail page", W.shows("Sammeln und andere Quellen") and not W.shows("Gathering and other sources"))
  check("settings", W.shows("Sprache", LootalyzerSettingsFrame) and not W.shows("Language", LootalyzerSettingsFrame))
  LZ.showList()
  check("list header", W.shows("Gesamtwert") and W.shows("Beginn"))
  languageRadio("client"):Click()
  check("back to the client's", LZ.db.settings.language == nil and W.shows("Total value") and W.shows("Started"))
end)

W.test("names: client language, then the window's language, then any other", function()
  local LZ = start("frFR", { language = "enUS" }, { npcNames = {
    deDE = { [42] = "Wolf (de)", [44] = "Eber" }, enUS = { [42] = "Wolf" }, esES = { [44] = "Jabalí" },
    frFR = { [43] = "Ours" } } })
  check("client language", LZ.npcName(43) == "Ours")
  check("window's language before others", LZ.npcName(42) == "Wolf", tostring(LZ.npcName(42)))
  check("else alphabetical", LZ.npcName(44) == "Eber", tostring(LZ.npcName(44)))
  LZ.db.settings.language = "deDE"
  check("chosen German", LZ.npcName(42) == "Wolf (de)", tostring(LZ.npcName(42)))
  W.locale = "enUS"
end)
