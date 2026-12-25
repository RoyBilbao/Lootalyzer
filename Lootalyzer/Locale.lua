-- Texts of the window, the settings and the chat messages in the languages Lootalyzer knows. Language
-- keys are the client's locale codes (GetLocale); text keys are upper case like the client's global
-- strings. The language in effect is the one chosen in the settings, else the client's if Lootalyzer
-- knows it, else English. A text missing in a language falls back to English.
--
-- Names of mobs and objects are not translated here: they come from the client (see Core.lua, Names).

local _, LZ = ...

local STRINGS = {}

STRINGS.enUS = {
  -- languages, shown in their own language
  LANGUAGE_enUS = "English",
  LANGUAGE_deDE = "Deutsch",

  -- session bar
  START_SESSION = "Start session",
  STOP_SESSION = "Stop session",
  STATUS_RUNNING = "#%d running",
  NO_SESSION_RUNNING = "No session running",
  STATUS_TOOLTIP = "Click to show the running session",
  PER_HOUR_VALUE = "%s per hour",
  RUNNING = "running",

  -- deleting
  DELETE = "Delete",
  CANCEL = "Cancel",
  DELETE_TOOLTIP = "Delete this session (asks first)",
  DELETE_RUNNING = "Stop the session before deleting it",
  DELETE_CONFIRM = "Delete session %s?\nThis cannot be undone.",

  -- small window
  SMALL_VIEW = "Small view",
  LARGE_VIEW = "Large window",
  MINI_STATS = "%s kills   %s XP/h",
  CLOSE = "Close",

  -- list
  SESSIONS = "Sessions",
  NO_SESSIONS = "No sessions recorded yet. /lz start begins one.",
  COL_STARTED = "Started",
  COL_CHARACTER = "Character",
  COL_ZONE = "Zone",
  COL_ACTIVE = "Active",
  COL_TOTAL_VALUE = "Total value",
  COL_PER_HOUR = "Per hour",
  COL_XP_HOUR = "XP/h",

  -- detail page
  DETAIL_SUB = "%s  ·  %s active  ·  level %s -> %s",
  UNKNOWN_ZONE = "unknown zone",
  MAP = "Map %d",
  TILE_TOTAL = "Total",
  TILE_PER_HOUR = "Per hour",
  TILE_GOLD = "Gold",
  TILE_ITEMS = "Items",
  TILE_XP = "XP",
  TILE_KILLS = "Kills",
  TILE_TOTAL_SUB = "gold + items + quests",
  TILE_PER_HOUR_SUB = "total per hour",
  TILE_GOLD_QUESTS = "+ %s quests",
  TILE_GOLD_LOOTED = "looted",
  TILE_ITEMS_SUB = "%s items (%s)",
  TILE_KILLS_SUB = "%d own killing blows",
  HEADING_MOBS = "Mobs (%d)",
  HEADING_SOURCES = "Gathering and other sources (%d)",
  HEADING_ITEMS = "Items (%d)",
  COL_MOB = "Mob (level)",
  COL_KILLS = "Kills",
  COL_OWN = "Own",
  COL_LOOTED = "Looted",
  COL_SKINNED = "Skinned",
  COL_XP_KILL = "XP/kill",
  COL_GOLD = "Gold",
  COL_ITEMS = "Items",
  COL_SOURCE = "Source",
  COL_NODES = "Nodes",
  COL_VALUE = "Value",
  COL_ITEM = "Item",
  COL_COUNT = "Count",
  COL_EACH = "Each",
  COL_FROM = "From",
  UNKNOWN_MOB = "Unknown mob",
  NPC = "NPC %d",
  MOB_ID = "NPC ID %d, level %s",
  SKINNED_FOREIGN = "%d skinned from other players' kills",
  CLICK_DROPS = "Click to show the drops",
  CLICK_ITEMS = "Click to show the items",
  OBJECT = "Object %d",
  OBJECT_ID = "Object ID %d",
  NAME_UNSURE = "* Name from the mouse tooltip: it may belong to another object.",
  ITEM_ID = "Item %d",
  LOOTED_CATCHES = "Looted: catches",
  LOOTED_OPENED = "Looted: opened",
  ITEM_UNKNOWN = "Which item was opened is not known",
  NODES_HELP = "Nodes: different sources; Looted: all loot windows",
  NOTE_PENDING = "%d items are still loading; their value follows.",
  NOTE_UNPRICED = "%d items have no price and count as 0.",
  NOTE_QUESTS = "%d quests turned in.",
  NOTE_OPENED = "%d looted containers were opened: their contents count, not their value (%s).",
  COUNT_OPENED = "%s (%s opened)",
  NOTE_REPORTS = "Kills by best report: %s",
  BY_SELF = "self", BY_PET = "pet", BY_GROUP = "group", BY_DIED = "died", BY_SEEN = "seen", BY_XP = "xp",
  BY_LOOT = "loot",

  -- kinds of loot
  KIND_MOB = "Loot",
  KIND_SKIN = "Skinning",
  KIND_MINE = "Mining",
  KIND_HERB = "Herbalism",
  KIND_FISH = "Fishing",
  KIND_PICKPOCKET = "Pick Pocket",
  KIND_OPEN = "Opening",
  KIND_OBJECT = "Object",
  KIND_ITEM = "Item",
  KIND_OTHER = "Other",

  -- prices
  PRICE_VENDOR = "vendor",
  PRICE_AUCTION = "auction house",
  PRICE_BEST = "best price",
  VENDOR_PRICE = "Vendor: %s",
  AUCTION_PRICE = "Auction house: %s",
  EACH = "%s each",
  NO_PRICE = "no price",
  AGE_OLD = "(older than 3 weeks)",
  AGE_TODAY = "(today)",
  AGE_DAYS = "(%d days old)",
  COUNTED = "Counted: %s (%s)",
  AFTER_CUT = "auction house, after the 5% cut",
  STILL_LOADING = "Still loading: counted once the item is known",
  COUNTED_ZERO = "Counted as 0",
  COPPER_SYMBOL = "c",

  -- minimap button
  MINIMAP_CLICK = "Click: show sessions",
  MINIMAP_RIGHT = "Right-click: settings",
  MINIMAP_DRAG = "Drag: move this button",

  -- settings
  SETTINGS = "Settings",
  SETTINGS_TITLE = "Lootalyzer Settings",
  ITEM_VALUE = "Item value",
  ITEM_VALUE_INTRO = "How looted items are valued in totals, per hour values and tables.",
  OPTION_BEST = "Best (default)",
  OPTION_BEST_TEXT = "The highest price known: vendor or auction house (after the 5% cut).\nWithout auction house prices this is the vendor price.",
  OPTION_AUCTION = "Auction house price",
  OPTION_AUCTION_TEXT = "The last price seen on the auction house (Auctionator scans) after\nthe 5% cut; the vendor price where none is known.",
  OPTION_VENDOR = "Vendor price",
  OPTION_VENDOR_TEXT = "What a vendor pays for the item.",
  NOTE_AUCTIONATOR = "Auction house prices come from Auctionator. Scan the auction house there to update them.",
  NOTE_NO_AUCTIONATOR = "Auctionator is not loaded: only vendor prices are known.",
  LANGUAGE = "Language",
  LANGUAGE_INTRO = "Language of the window, the settings and the chat messages.\nNames of mobs and objects come from the game client.",
  LANGUAGE_CLIENT = "Game client (%s)",

  -- chat
  ERROR_IN = "|cfff07a70Error in %s:|r %s (saved; /lz errors)",
  SUM_KILLS = "  %d kills (%d own killing blows), %d loot windows, %d items, %s looted",
  SUM_XP = "  XP: +%d (%d/h), level %s -> %s",
  SUM_XP_FROM = "  XP from mobs %d, quests %d, other %d",
  SUM_QUESTS = "  %d quests turned in, %s reward",
  SUM_GATHERING = "  Gathering/other: %s",
  ALREADY_RUNNING = "A session is already running (/lz stop ends it).",
  STARTED = "Session #%d started.",
  NOT_RUNNING = "No session running (/lz start).",
  STOPPED = "Session stopped. /reload writes it to disk.",
  NO_SESSIONS_CHAT = "No sessions recorded yet (/lz start).",
  OLDER_NOT_SHOWN = "(%d older sessions not shown)",
  USAGE_MOBS = "Usage: /lz mobs [number] (see /lz list)",
  MOBS_OF = "Mobs of session #%d (%d entries):",
  MOBS_KILLS = "%d kills",
  MOBS_OWN = "%d own blows",
  MOBS_LOOTED = "looted",
  MOBS_FOREIGN = " (%d foreign kills)",
  USAGE_DELETE = "Usage: /lz delete <number> (see /lz list)",
  STOP_FIRST = "Stop the session first (/lz stop).",
  DELETED = "Session #%d deleted.",
  ERRORS_CLEARED = "Errors cleared.",
  NO_ERRORS = "No errors recorded.",
  ERRORS_STACKS = "The full stacks are in the SavedVariables (LootalyzerDB.errors) after /reload.",
  NO_SESSION_RUNNING_CHAT = "No session running.",
  COMMANDS = "Commands: /lz start | stop | show | settings | list | mobs [n] | delete <n> | errors [clear] | apis",
  BLOCKED = "|cfff07a70Blocked by the client:|r",
  CONTINUES = "Session #%d continues (/lz stop ends it).",
}

STRINGS.deDE = {
  LANGUAGE_enUS = "English",
  LANGUAGE_deDE = "Deutsch",

  START_SESSION = "Session starten",
  STOP_SESSION = "Session beenden",
  STATUS_RUNNING = "#%d läuft",
  NO_SESSION_RUNNING = "Keine Session läuft",
  STATUS_TOOLTIP = "Klicken: laufende Session anzeigen",
  PER_HOUR_VALUE = "%s pro Stunde",
  RUNNING = "läuft",

  DELETE = "Löschen",
  CANCEL = "Abbrechen",
  DELETE_TOOLTIP = "Diese Session löschen (mit Rückfrage)",
  DELETE_RUNNING = "Die Session vor dem Löschen beenden",
  DELETE_CONFIRM = "Session %s löschen?\nDas lässt sich nicht rückgängig machen.",

  SMALL_VIEW = "Kleine Ansicht",
  LARGE_VIEW = "Großes Fenster",
  MINI_STATS = "%s Kills   %s EP/h",
  CLOSE = "Schließen",

  SESSIONS = "Sessions",
  NO_SESSIONS = "Noch keine Sessions aufgezeichnet. /lz start beginnt eine.",
  COL_STARTED = "Beginn",
  COL_CHARACTER = "Charakter",
  COL_ZONE = "Gebiet",
  COL_ACTIVE = "Aktiv",
  COL_TOTAL_VALUE = "Gesamtwert",
  COL_PER_HOUR = "Pro Stunde",
  COL_XP_HOUR = "EP/h",

  DETAIL_SUB = "%s  ·  %s aktiv  ·  Stufe %s -> %s",
  UNKNOWN_ZONE = "unbekanntes Gebiet",
  MAP = "Karte %d",
  TILE_TOTAL = "Gesamt",
  TILE_PER_HOUR = "Pro Stunde",
  TILE_GOLD = "Gold",
  TILE_ITEMS = "Gegenstände",
  TILE_XP = "EP",
  TILE_KILLS = "Kills",
  TILE_TOTAL_SUB = "Gold + Gegenstände + Quests",
  TILE_PER_HOUR_SUB = "Gesamt pro Stunde",
  TILE_GOLD_QUESTS = "+ %s Quests",
  TILE_GOLD_LOOTED = "gelootet",
  TILE_ITEMS_SUB = "%s Gegenstände (%s)",
  TILE_KILLS_SUB = "%d eigene Todesstöße",
  HEADING_MOBS = "Mobs (%d)",
  HEADING_SOURCES = "Sammeln und andere Quellen (%d)",
  HEADING_ITEMS = "Gegenstände (%d)",
  COL_MOB = "Mob (Stufe)",
  COL_KILLS = "Kills",
  COL_OWN = "Eigene",
  COL_LOOTED = "Gelootet",
  COL_SKINNED = "Gehäutet",
  COL_XP_KILL = "EP/Kill",
  COL_GOLD = "Gold",
  COL_ITEMS = "Gegenst.",
  COL_SOURCE = "Quelle",
  COL_NODES = "Vorkommen",
  COL_VALUE = "Wert",
  COL_ITEM = "Gegenstand",
  COL_COUNT = "Anzahl",
  COL_EACH = "Stück",
  COL_FROM = "Herkunft",
  UNKNOWN_MOB = "Unbekannter Mob",
  NPC = "NPC %d",
  MOB_ID = "NPC-ID %d, Stufe %s",
  SKINNED_FOREIGN = "%d von Kills anderer Spieler gehäutet",
  CLICK_DROPS = "Klicken: Beute anzeigen",
  CLICK_ITEMS = "Klicken: Gegenstände anzeigen",
  OBJECT = "Objekt %d",
  OBJECT_ID = "Objekt-ID %d",
  NAME_UNSURE = "* Name aus dem Maus-Tooltip: er kann zu einem anderen Objekt gehören.",
  ITEM_ID = "Gegenstand %d",
  LOOTED_CATCHES = "Gelootet: Fänge",
  LOOTED_OPENED = "Gelootet: geöffnet",
  ITEM_UNKNOWN = "Welcher Gegenstand geöffnet wurde, ist nicht bekannt",
  NODES_HELP = "Vorkommen: verschiedene Quellen; Gelootet: alle Lootfenster",
  NOTE_PENDING = "%d Gegenstände werden noch geladen; ihr Wert folgt.",
  NOTE_UNPRICED = "%d Gegenstände haben keinen Preis und zählen 0.",
  NOTE_QUESTS = "%d Quests abgegeben.",
  NOTE_OPENED = "%d geplünderte Behälter wurden geöffnet: ihr Inhalt zählt, nicht ihr Wert (%s).",
  COUNT_OPENED = "%s (%s geöffnet)",
  NOTE_REPORTS = "Kills nach bester Meldung: %s",
  BY_SELF = "selbst", BY_PET = "Begleiter", BY_GROUP = "Gruppe", BY_DIED = "gestorben", BY_SEEN = "gesehen",
  BY_XP = "EP", BY_LOOT = "Loot",

  KIND_MOB = "Beute",
  KIND_SKIN = "Kürschnerei",
  KIND_MINE = "Bergbau",
  KIND_HERB = "Kräuterkunde",
  KIND_FISH = "Angeln",
  KIND_PICKPOCKET = "Taschendiebstahl",
  KIND_OPEN = "Öffnen",
  KIND_OBJECT = "Objekt",
  KIND_ITEM = "Gegenstand",
  KIND_OTHER = "Sonstiges",

  PRICE_VENDOR = "Händler",
  PRICE_AUCTION = "Auktionshaus",
  PRICE_BEST = "bester Preis",
  VENDOR_PRICE = "Händler: %s",
  AUCTION_PRICE = "Auktionshaus: %s",
  EACH = "%s pro Stück",
  NO_PRICE = "kein Preis",
  AGE_OLD = "(älter als 3 Wochen)",
  AGE_TODAY = "(heute)",
  AGE_DAYS = "(%d Tage alt)",
  COUNTED = "Gezählt: %s (%s)",
  AFTER_CUT = "Auktionshaus, nach 5 % Gebühr",
  STILL_LOADING = "Wird noch geladen: zählt, sobald der Gegenstand bekannt ist",
  COUNTED_ZERO = "Zählt 0",
  COPPER_SYMBOL = "k",

  MINIMAP_CLICK = "Klicken: Sessions anzeigen",
  MINIMAP_RIGHT = "Rechtsklick: Einstellungen",
  MINIMAP_DRAG = "Ziehen: Knopf verschieben",

  SETTINGS = "Einstellungen",
  SETTINGS_TITLE = "Lootalyzer – Einstellungen",
  ITEM_VALUE = "Wert der Gegenstände",
  ITEM_VALUE_INTRO = "Wie gelootete Gegenstände in Summen, Stundenwerten und Tabellen bewertet werden.",
  OPTION_BEST = "Bester Preis (Standard)",
  OPTION_BEST_TEXT = "Der höchste bekannte Preis: Händler oder Auktionshaus (nach 5 % Gebühr).\nOhne Auktionshauspreise ist das der Händlerpreis.",
  OPTION_AUCTION = "Auktionshauspreis",
  OPTION_AUCTION_TEXT = "Der zuletzt im Auktionshaus gesehene Preis (Auctionator-Scans) nach\n5 % Gebühr; der Händlerpreis, wo keiner bekannt ist.",
  OPTION_VENDOR = "Händlerpreis",
  OPTION_VENDOR_TEXT = "Was ein Händler für den Gegenstand zahlt.",
  NOTE_AUCTIONATOR = "Auktionshauspreise kommen von Auctionator. Dort das Auktionshaus scannen, um sie zu aktualisieren.",
  NOTE_NO_AUCTIONATOR = "Auctionator ist nicht geladen: nur Händlerpreise sind bekannt.",
  LANGUAGE = "Sprache",
  LANGUAGE_INTRO = "Sprache des Fensters, der Einstellungen und der Chat-Meldungen.\nNamen von Mobs und Objekten kommen vom Spielclient.",
  LANGUAGE_CLIENT = "Spielclient (%s)",

  ERROR_IN = "|cfff07a70Fehler in %s:|r %s (gespeichert; /lz errors)",
  SUM_KILLS = "  %d Kills (%d eigene Todesstöße), %d Lootfenster, %d Gegenstände, %s gelootet",
  SUM_XP = "  EP: +%d (%d/h), Stufe %s -> %s",
  SUM_XP_FROM = "  EP von Mobs %d, Quests %d, Sonstiges %d",
  SUM_QUESTS = "  %d Quests abgegeben, %s Belohnung",
  SUM_GATHERING = "  Sammeln/Sonstiges: %s",
  ALREADY_RUNNING = "Es läuft bereits eine Session (/lz stop beendet sie).",
  STARTED = "Session #%d gestartet.",
  NOT_RUNNING = "Keine Session läuft (/lz start).",
  STOPPED = "Session beendet. /reload schreibt sie auf die Festplatte.",
  NO_SESSIONS_CHAT = "Noch keine Sessions aufgezeichnet (/lz start).",
  OLDER_NOT_SHOWN = "(%d ältere Sessions nicht angezeigt)",
  USAGE_MOBS = "Aufruf: /lz mobs [Nummer] (siehe /lz list)",
  MOBS_OF = "Mobs der Session #%d (%d Einträge):",
  MOBS_KILLS = "%d Kills",
  MOBS_OWN = "%d eigene Todesstöße",
  MOBS_LOOTED = "gelootet",
  MOBS_FOREIGN = " (%d fremde Kills)",
  USAGE_DELETE = "Aufruf: /lz delete <Nummer> (siehe /lz list)",
  STOP_FIRST = "Erst die Session beenden (/lz stop).",
  DELETED = "Session #%d gelöscht.",
  ERRORS_CLEARED = "Fehler gelöscht.",
  NO_ERRORS = "Keine Fehler aufgezeichnet.",
  ERRORS_STACKS = "Die vollständigen Stacks stehen nach /reload in den SavedVariables (LootalyzerDB.errors).",
  NO_SESSION_RUNNING_CHAT = "Keine Session läuft.",
  COMMANDS = "Befehle: /lz start | stop | show | settings | list | mobs [n] | delete <n> | errors [clear] | apis",
  BLOCKED = "|cfff07a70Vom Client blockiert:|r",
  CONTINUES = "Session #%d läuft weiter (/lz stop beendet sie).",
}

LZ.strings = STRINGS

-- Languages in the order of the settings window.
LZ.LANGUAGES = { "enUS", "deDE" }

-- The language chosen in the settings (nil = the game client's).
function LZ.chosenLanguage()
  local language = LZ.db and LZ.db.settings and LZ.db.settings.language
  if STRINGS[language] then return language end
end

-- The client's language if Lootalyzer knows it, else English.
function LZ.clientLanguage()
  local locale = GetLocale()
  return STRINGS[locale] and locale or "enUS"
end

-- The language in effect.
function LZ.language() return LZ.chosenLanguage() or LZ.clientLanguage() end

-- LZ.L.KEY: the text in the language in effect (English if missing there, the key if missing everywhere)
LZ.L = setmetatable({}, {
  __index = function(_, key)
    return STRINGS[LZ.language()][key] or STRINGS.enUS[key] or key
  end,
})

-- Fixed labels (titles, column headers, buttons) are set through LZ.setText and set again when the
-- language changes.
local labels = {}

function LZ.setText(widget, key, ...)
  labels[widget] = { key = key, n = select("#", ...), ... }
  local text = LZ.L[key]
  if select("#", ...) > 0 then text = text:format(...) end
  widget:SetText(text)
end

-- Switches the language (nil = the game client's) and draws everything again.
function LZ.setLanguage(language)
  LZ.db.settings.language = language
  for widget, label in pairs(labels) do LZ.setText(widget, label.key, unpack(label, 1, label.n)) end
  if LZ.refreshWindow then LZ.refreshWindow() end
  if LZ.refreshSettings then LZ.refreshSettings() end
  if LZ.refreshMini then LZ.refreshMini() end
end
