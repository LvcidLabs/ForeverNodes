-- From the addon directory: lua Tools/test_record.lua (Lua 5.1).
-- Drive Record.lua with the game's spellcast and loot events, without a WoW client.
local now, x, source, target, tooltip = 100, 0.1
local targetName = "Copper Vein"
local hidden = {}
function issecretvalue(value) return value == hidden end
local HBD = {}
function HBD:GetPlayerZonePosition() return x, 0.5, 9999 end
function LibStub() return HBD end
function GetTime() return now end
function GetNumLootItems() return 1 end
function GetLootSourceInfo() return source end
function UnitGUID() return target end
function UnitName() return targetName end
function strsplit(sep, text)
    local parts = {}
    for part in text:gmatch("[^-]+") do parts[#parts + 1] = part end
    return unpack(parts)
end
local spells = { [2575] = "Mining", [2366] = "Herb Gathering" }
C_Spell = { GetSpellName = function(id) return spells[id] end }
local readTooltip
C_Timer = { NewTicker = function(_, fn) readTooltip = fn end }
local objectTip
Enum = { TooltipDataType = { Object = 4 } }
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) objectTip = fn end }
GameTooltip = { IsShown = function() return true end }
GameTooltipTextLeft1 = { GetText = function() return tooltip end }

local frames = {}
function CreateFrame()
    local f = { events = {} }
    function f:RegisterEvent(event) self.events[event] = true end
    function f:RegisterUnitEvent(event, unit) self.events[event] = unit end
    function f:SetScript(key, fn) self[key] = fn end
    frames[#frames + 1] = f
    return f
end
local function fire(event, ...)
    for _, f in ipairs(frames) do
        local filter = f.events[event]
        if filter and (filter == true or filter == (...)) then f:OnEvent(event, ...) end
    end
end
local function cast(event, guid, spell)
    fire("UNIT_SPELLCAST_" .. event, "player", guid, spell or 2575)
end
local function object(id) return "GameObject-0-1-2-3-" .. id .. "-4" end
local function loot(guid)
    source = guid
    fire("LOOT_READY")
end

local db = { recordHerb = true, recordOre = true }
local FN = { db = db, byKey = {}, enabled = {}, CHAT_TAG = "", MEDIA = "", PointsChanged = function() end }
assert(loadfile("Data.lua"))("ForeverNodes", FN)
for _, node in ipairs(FN.nodes) do FN.byKey[node.key] = node end
assert(loadfile("Record.lua"))("ForeverNodes", FN)
FN:LoadRecorded()

-- A chest opened inside the 15-second window must not look like the cancelled gather.
for _, event in ipairs({ "INTERRUPTED", "FAILED", "FAILED_QUIET" }) do
    cast("START", event)
    cast(event, event)
    now = now + 2
    loot(object(2843))
    assert(not next(db.recordedPoints) and not next(db.recordedNodes), event .. " recorded a chest")
end

-- When the cast GUID is unavailable, only a failure of the same kind cancels it.
cast("START", hidden, 2366)
cast("FAILED", hidden)
cast("SUCCEEDED", hidden, 2366)
loot(object(1617))
assert(db.recordedPoints.silverleaf[9999][1] == x)
cast("START", hidden, 2366)
cast("INTERRUPTED", hidden, 2366)
loot(object(2843))
assert(not db.recordedNodes.gather_2843)

-- An older cast, another player and a nearby creature's loot must not cancel our vein.
target = object(1731)
cast("START", "vein")
cast("FAILED", "old")
fire("UNIT_SPELLCAST_INTERRUPTED", "party1", "vein", 2575)
loot("Creature-0-1-2-3-2348-4")
assert(not db.recordedPoints.copper_vein and not next(db.recordedNodes))
x, target = 0.2, nil
cast("SUCCEEDED", "vein")
loot(nil)
assert(db.recordedPoints.copper_vein[9999][1] == 0.1, "lost the target or cast position")

-- Loot may arrive first. A late success must not arm a second recording.
cast("START", "herb", 2366)
loot(object(1618))
cast("SUCCEEDED", "herb", 2366)
loot(object(2843))
assert(db.recordedPoints.peacebloom[9999][1] == 0.2 and not db.recordedNodes.gather_2843)

-- A success without a start still works. An ID known only to Record.lua must not
-- use an unrelated tooltip to name a newly discovered type.
tooltip = "Giant Moss Creeper"
readTooltip()
cast("SUCCEEDED", "thorium")
loot(object(180215))
local node = db.recordedNodes.hakkari_thorium_vein
assert(node and node.id == 180215 and node.name == "Hakkari Thorium Vein", "saved a creature's name")

-- Learn the game's localized name on a repeat visit, even at the exact same spot.
-- Preserve the node object, saved points and the player's unticked selection.
local key = "hakkari_thorium_vein"
local original, points = FN.byKey[key], db.recordedPoints[key][9999]
FN.enabled[key] = nil
local refreshed = 0
function FN:RefreshOptions() refreshed = refreshed + 1 end
target, targetName = object(180215), "Hakkari-Thoriumader"
cast("START", "repeat")
loot(target)
assert(node.name == targetName and original.name == targetName, "lost the localized target name")
assert(FN.byKey[key] == original and not FN.enabled[key] and refreshed == 1)
assert(db.recordedPoints[key][9999] == points and #points == 2)

-- A different target cannot supply the name. A GUID lookup can, when supported.
function UnitNameFromGUID(guid)
    if guid == object(19903) then return "Индарилиевая жила" end
    error("unavailable")
end
cast("START", "other")
loot(object(19903))
assert(db.recordedNodes.indurium_mineral_vein.name == "Индарилиевая жила")

-- Only an identified object tooltip can name a new type. A later unverified
-- tooltip cannot rename that type or redirect its next spot to another vein.
target = nil
objectTip(GameTooltip, { id = 654624, lines = { { leftText = "海加尔草" } } })
cast("START", "plant", 2366)
loot(object(654624))
assert(db.recordedNodes.hyjal_silphium.name == "海加尔草")
UnitNameFromGUID = nil
now = now + 20
local wrong = { id = 654624, lines = { { leftText = "Other tooltip" } } }
objectTip({}, wrong)
function GameTooltip:GetPrimaryTooltipData() return {} end
objectTip(GameTooltip, wrong)
GameTooltip.GetPrimaryTooltipData = nil
objectTip(GameTooltip, hidden)
objectTip(GameTooltip, { id = 654624, lines = { hidden } })
cast("START", "plant again", 2366)
loot(object(654624))
assert(db.recordedNodes.hyjal_silphium.name == "海加尔草")
target, targetName = object(999991), "Échantillon"
cast("START", "new")
loot(target)
target, tooltip, x = nil, "Copper Vein", 0.4
readTooltip()
cast("START", "again")
loot(object(999991))
assert(db.recordedNodes.gather_999991.name == "Échantillon" and #db.recordedPoints.gather_999991[9999] == 4)

-- A known name alone can still identify a node. The same fallback must not create one.
tooltip = "Iron Deposit"
readTooltip()
cast("START", "iron")
loot(nil)
assert(db.recordedPoints.iron_deposit[9999][1] == x)
tooltip = "Giant Moss Creeper"
readTooltip()
cast("START", "unknown")
loot(nil)
assert(not db.recordedNodes.gather_giant_moss_creeper)
print("Gather recording checks passed")
