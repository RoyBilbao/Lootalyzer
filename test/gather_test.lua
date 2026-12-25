-- Gathering and other sources: object names (cast target, world tooltip, per language), opened bag
-- items (clams, lockboxes) and fishing by zone.
local W = dofile(TEST_DIR .. "/wow.lua")
local check, fire, advance = W.check, W.fire, W.advance

local MINING, OPENING = 2575, 3365
local VEIN = 1735
local CHEST = 74448
local BOBBER = 35591
local CLAM = 5523
local CLAM_GUID = "Item-1-0-4000000ABCDEF01"

W.items[CLAM] = { name = "Small Barnacled Clam", quality = 1, sellPrice = 0, icon = 134432 }
W.items[5504] = { name = "Tangy Clam Meat", quality = 1, sellPrice = 4, icon = 133972 }
W.items[6303] = { name = "Raw Slitherskin Mackerel", quality = 1, sellPrice = 1, icon = 133918 }

local function begin(db)
  local LZ = W.start(db or { locale = "enUS" })
  W.slash("start")
  return LZ
end

-- L lines of the running session, with t replaced by 0
local function lootLines(LZ)
  local out = {}
  for _, line in ipairs(LZ.session.log) do
    if line:sub(1, 2) == "L|" then out[#out + 1] = (line:gsub("^L|%d+|", "L|0|")) end
  end
  return table.concat(out, "\n")
end

local function sources(LZ)
  local names = {}
  W.slash("show")
  LZ.showDetail(LZ.indexOf(LZ.session))
  for _, row in ipairs(LZ.summarize(LZ.session).nodes) do names[#names + 1] = row.key end
  return names
end

-- visible row whose first cell (plain, without marker and icon) is exactly the text
local function row(text)
  for _, r in ipairs(W.rowsWith(text)) do
    if W.plain(r.cells[1].text):gsub("^[%+%-]? *", "") == text then return r end
  end
end

local function cells(r)
  local out = {}
  for i, cell in ipairs(r.cells) do out[i] = cell.shown and W.plain(cell.text or "") or "" end
  return out
end

-- Objects --------------------------------------------------------------------------

W.test("mining: the node's name comes with the cast", function()
  local LZ = begin()
  W.cast(MINING, "Iron Deposit")
  W.lootWindow({ { guid = W.object(VEIN), itemId = 2772, count = 2 } })
  check("L line", lootLines(LZ) == "L|0|mine|1735|0|2548|0|2772:2|0|0", lootLines(LZ))
  check("name learned", LZ.db.objectNames.enUS and LZ.db.objectNames.enUS[VEIN] == "Iron Deposit")
  sources(LZ)
  check("shown by name", row("Mining: Iron Deposit") ~= nil)
end)

W.test("a chest opened without a cast: name from the world tooltip", function()
  local LZ = begin()
  W.hover("Battered Chest")
  advance(1)
  W.lootWindow({ { guid = W.object(CHEST), itemId = 6303, count = 1 } }, 80)
  check("name learned", LZ.objectName(CHEST) == "Battered Chest")
  check("kind object", lootLines(LZ):find("L|0|object|74448|", 1, true) ~= nil, lootLines(LZ))
end)

W.test("the cast's target wins over the tooltip", function()
  local LZ = begin()
  W.hover("Something Else")
  W.cast(OPENING, "Solid Chest")
  W.lootWindow({ { guid = W.object(CHEST), itemId = 6303, count = 1 } })
  check("name", LZ.objectName(CHEST) == "Solid Chest", tostring(LZ.objectName(CHEST)))
end)

W.test("dungeon: empty cast target, name from the tooltip when a long cast starts", function()
  local LZ = begin()
  W.hover("Large Solid Chest")
  advance(1)
  W.fire("UNIT_SPELLCAST_SENT", "player", "", "Cast-3-1", OPENING)
  GameTooltip:Hide() -- the cursor leaves the chest while opening
  advance(5)
  W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-1", OPENING)
  W.lootWindow({ { guid = W.object(CHEST), itemId = 6303, count = 1 } })
  check("name", LZ.objectName(CHEST) == "Large Solid Chest", tostring(LZ.objectName(CHEST)))
  check("kind open", lootLines(LZ):find("L|0|open|74448|", 1, true) ~= nil, lootLines(LZ))
end)

W.test("a tooltip still shown when the cast starts counts even if it appeared long before", function()
  local LZ = begin()
  W.hover("Large Solid Chest")
  advance(10)
  W.cast(OPENING, "")
  W.lootWindow({ { guid = W.object(CHEST), itemId = 6303, count = 1 } })
  check("name", LZ.objectName(CHEST) == "Large Solid Chest", tostring(LZ.objectName(CHEST)))
end)

-- Opens CHEST (or another spawn of it) in a dungeon: no cast target, the name from the tooltip.
local function openInDungeon(name, spawn)
  W.hover(name)
  W.cast(OPENING, "")
  W.lootWindow({ { guid = W.object(CHEST, spawn), itemId = 6303, count = 1 } })
end

W.test("names from the tooltip are unsure, from the cast target sure", function()
  local LZ = begin()
  openInDungeon("Large Solid Chest")
  local name, unsure = LZ.objectName(CHEST)
  check("unsure", name == "Large Solid Chest" and unsure == true, tostring(unsure))
  W.cast(MINING, "Iron Deposit")
  W.lootWindow({ { guid = W.object(VEIN), itemId = 2772, count = 1 } })
  name, unsure = LZ.objectName(VEIN)
  check("sure", name == "Iron Deposit" and unsure == false)
end)

W.test("a sure name is not replaced by an unsure one", function()
  local LZ = begin()
  W.cast(OPENING, "Large Solid Chest")
  W.lootWindow({ { guid = W.object(CHEST), itemId = 6303, count = 1 } })
  openInDungeon("Mailbox", "0000000002") -- interact key, cursor over a mailbox
  local name, unsure = LZ.objectName(CHEST)
  check("kept", name == "Large Solid Chest" and unsure == false, name)
  W.hover("Mailbox")
  advance(1)
  W.lootWindow({ { guid = W.object(CHEST, "0000000003"), itemId = 6303, count = 1 } }) -- no cast
  check("kept without a cast too", LZ.objectName(CHEST) == "Large Solid Chest")
end)

W.test("an unsure name is replaced by a newer one, sure or unsure", function()
  local LZ = begin()
  openInDungeon("Mailbox")
  openInDungeon("Large Solid Chest", "0000000002")
  local name, unsure = LZ.objectName(CHEST)
  check("newer unsure", name == "Large Solid Chest" and unsure == true, name)
  W.cast(OPENING, "Large Solid Chest")
  W.lootWindow({ { guid = W.object(CHEST, "0000000003"), itemId = 6303, count = 1 } })
  name, unsure = LZ.objectName(CHEST)
  check("sure now", name == "Large Solid Chest" and unsure == false)
  check("mark removed", next(LZ.db.objectNamesUnsure) == nil)
end)

W.test("an unsure name is marked in the window", function()
  local LZ = begin()
  openInDungeon("Large Solid Chest")
  sources(LZ)
  local r = row("Opening: Large Solid Chest *")
  check("asterisk", r ~= nil)
  r.scripts.OnEnter(r)
  check("tooltip says why", W.plain(table.concat(GameTooltip.lines, " ")):find("Name from the mouse tooltip", 1, true)
    ~= nil, table.concat(GameTooltip.lines, " | "))
end)

W.test("old or foreign tooltips are not taken as names", function()
  local LZ = begin()
  W.hover("Battered Chest")
  advance(5) -- too long ago
  W.lootWindow({ { guid = W.object(CHEST), itemId = 6303, count = 1 } })
  check("too old", LZ.objectName(CHEST) == nil)
  W.hover("Bag Slot", LootalyzerMinimapButton) -- a frame's tooltip, not the world
  W.lootWindow({ { guid = W.object(CHEST, "0000000002"), itemId = 6303, count = 1 } })
  check("not from a frame", LZ.objectName(CHEST) == nil)
end)

W.test("names are kept per language", function()
  local LZ = begin()
  W.cast(MINING, "Iron Deposit")
  W.lootWindow({ { guid = W.object(VEIN), itemId = 2772, count = 1 } })
  W.slash("stop")
  W.locale = "deDE"
  LZ = W.start(LZ.db)
  check("English kept, shown until a German name is known", LZ.objectName(VEIN) == "Iron Deposit")
  W.slash("start")
  W.cast(MINING, "Eisenvorkommen")
  W.lootWindow({ { guid = W.object(VEIN, "0000000002"), itemId = 2772, count = 1 } })
  check("German name", LZ.objectName(VEIN) == "Eisenvorkommen")
  check("English still there", LZ.db.objectNames.enUS[VEIN] == "Iron Deposit")
  W.locale = "enUS"
  check("English again in an English client", LZ.objectName(VEIN) == "Iron Deposit")
end)

-- Opened bag items -----------------------------------------------------------------

W.test("a clam opened from the bags: its item id from the bag", function()
  local LZ = begin()
  W.bags[0] = { [3] = { itemId = CLAM, guid = CLAM_GUID } }
  W.lootWindow({ { guid = CLAM_GUID, itemId = 5504, count = 1 } })
  check("L line", lootLines(LZ) == "L|0|item|5523|0|2548|0|5504:1|0|0", lootLines(LZ))
  sources(LZ)
  local r = W.rowsWith("Small Barnacled Clam")[1]
  check("shown by item name", r ~= nil)
  check("no nodes, one opened", r and cells(r)[2] == "-" and cells(r)[3] == "1", r and table.concat(cells(r), " | "))
end)

W.test("without the bag lookup: the item used right before", function()
  local LZ = begin()
  C_Item.GetItemGUID = nil
  W.bags[0] = { [3] = { itemId = CLAM, guid = CLAM_GUID } }
  W.useBagItem(0, 3)
  W.lootWindow({ { guid = CLAM_GUID, itemId = 5504, count = 1 } })
  check("from the use", lootLines(LZ):find("L|0|item|5523|", 1, true) ~= nil, lootLines(LZ))
  W.useBagItem(0, 3)
  advance(5) -- too long ago
  W.lootWindow({ { guid = "Item-1-0-4000000ABCDEF02", itemId = 5504, count = 1 } })
  check("too old: unknown", lootLines(LZ):find("L|0|item|0|", 1, true) ~= nil, lootLines(LZ))
end)

W.test("an unknown opened item stays one row", function()
  local LZ = begin()
  C_Item.GetItemGUID = nil
  W.lootWindow({ { guid = CLAM_GUID, itemId = 5504, count = 1 } })
  sources(LZ)
  check("row", row("Item") ~= nil)
end)

-- Fishing --------------------------------------------------------------------------

W.test("fishing: grouped by zone, the bobber is not a source", function()
  local LZ = begin()
  W.fishing = true
  W.lootWindow({ { guid = W.object(BOBBER, "0000000001"), itemId = 6303, count = 1 } })
  advance(10)
  W.lootWindow({ { guid = W.object(BOBBER, "0000000002"), itemId = 6303, count = 1 } })
  W.fishing = false
  local l = lootLines(LZ)
  check("L lines unchanged", select(2, l:gsub("L|0|fish|35591|0|2548|", "")) == 2, l)
  local keys = sources(LZ)
  check("one source", #keys == 1 and keys[1] == "fish:map:2548", table.concat(keys, ", "))
  local r = row("Fishing: Riverglades")
  check("shown by zone", r ~= nil)
  check("two catches, no nodes", r and cells(r)[2] == "-" and cells(r)[3] == "2", r and table.concat(cells(r), " | "))
end)

W.test("/lz apis lists the new functions", function()
  W.start({ locale = "enUS" })
  W.slash("apis")
  local text = table.concat(W.printed, "\n")
  check("functions", text:find("C_Item.GetItemGUID", 1, true) and text:find("C_Container.UseContainerItem", 1, true))
  check("event", text:find("event UNIT_SPELLCAST_SENT", 1, true) ~= nil)
end)
