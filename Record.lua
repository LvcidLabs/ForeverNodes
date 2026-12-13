local _, FN = ...

-- Recording fishing pools ----------------------------------------------------------
-- The bundled data has no locations for several pool types, so the addon learns
-- them: when a catch comes out of a pool, the pool's spot is saved. A pool type
-- that is not in the list yet is added to the Fishing list, unticked.
--
-- Two ways to tell that a catch came from a pool, and which one:
--   1. The loot's source. Open-water loot comes from the bobber; if the game
--      names a different object, that object is the pool.
--   2. The pool the player pointed at. Hovering a pool shows its name, the only
--      place the game gives an addon an object's name. A pool hovered shortly
--      before the catch (as when aiming the cast) is taken to be the one fished.

local HBD = LibStub("HereBeDragons-2.0")

local BOBBER = 35591
local CAST_DISTANCE = 13 -- yards from the player to where the bobber usually lands
local MERGE = 0.004      -- map fraction: closer than this to a known spot is the same pool
local HOVER_WINDOW = 90  -- seconds a hovered pool stays the likely source of the next catch
local CAST_WINDOW = 45   -- seconds after a Fishing cast in which loot counts as a catch

-- Pool object ID -> the bundled node it belongs to.
local KNOWN = {
    firefin_snapper_school = { 180902, 180683, 180657, 180752 },
    oily_blackmouth_school = { 180750, 180900, 180682, 180664, 180582 },
    sagefish_school = { 180656, 180663 },
    greater_sagefish_school = { 180684 },
    stonescale_eel_swarm = { 180712 },
    floating_debris = { 180655 },
    floating_wreckage = { 180685, 180662, 180901, 180751 },
}
local keyByID = {}
for key, ids in pairs(KNOWN) do
    for _, id in ipairs(ids) do keyByID[id] = key end
end

-- Pool types the game has but the bundled data has no locations for.
local NAMES = {
    [180658] = "School of Deviate Fish",
    [180753] = "Patch of Elemental Water",
    [180248] = "School of Tastyfish",
    [180184] = "School of Fish",
    [180369] = "Muddy Churning Waters",
    [572928] = "School of Whimsyfin",
}

-- Words that mark an object name as a fishing pool, for types in neither table.
local POOL_WORDS = { "School", "Swarm", "Wreckage", "Debris", "Patch of", "Churning", "Pool" }

local function Say(text)
    print(FN.CHAT_TAG .. text)
end

local function Debug(text)
    if FN.db and FN.db.debug then Say(text) end
end

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function ObjectID(guid)
    if IsSecret(guid) or type(guid) ~= "string" then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    id = tonumber(id)
    if kind == "GameObject" and id and id > 0 then return id end
end

local function ReadableName(name)
    if not IsSecret(name) and type(name) == "string" and name:find("%S")
        and name ~= UNKNOWN and name ~= UNKNOWNOBJECT then return name end
end

-- Whether the cursor is over the game world itself (a herb, vein or pool), not over a window,
-- the minimap or an addon's panel. A tooltip shown over the world names the object pointed
-- at; one over a window may be a label in a list (like Forever Fishing's nearby pools).
local function MouseOverWorld()
    if GetMouseFoci then
        for _, frame in ipairs(GetMouseFoci() or {}) do
            if frame ~= WorldFrame then return false end
        end
        return true
    end
    local focus = GetMouseFocus and GetMouseFocus()
    return focus == nil or focus == WorldFrame
end

-- The last tooltip title seen, and whether it was over the world (see above).
local hoveredName, hoveredAt, hoveredInWorld
local tipName, tipID, tipAt
local OnTooltipRead -- set further down: remembers the tooltip if it names a pool
local function ReadableTable(t)
    return not IsSecret(t) and type(t) == "table" and not (issecrettable and issecrettable(t))
end
if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Object then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Object, function(tip, data)
        if not tip or tip ~= GameTooltip or (tip.IsForbidden and tip:IsForbidden()) then return end
        if not ReadableTable(data) then return end
        if tip.GetPrimaryTooltipData then
            local primary = tip:GetPrimaryTooltipData()
            if not ReadableTable(primary) or primary ~= data then return end
        end
        if not ReadableTable(data.lines) or not ReadableTable(data.lines[1]) then return end
        local title = ReadableName(data.lines[1].leftText)
        if not title then return end
        hoveredName, hoveredAt, hoveredInWorld = title, GetTime(), true
        if OnTooltipRead then OnTooltipRead() end
        -- Only an identified object tooltip can name a discovery. Keep it
        -- separate from the unverified first line polled by ReadTooltip.
        if IsSecret(data.guid) then return end
        local id = ObjectID(data.guid)
        if not data.guid and not IsSecret(data.id) then id = data.id end
        if type(id) == "number" and id > 0 then tipName, tipID, tipAt = title, id, hoveredAt end
    end)
end

-- A second way to see what the cursor is over, in case the client does not send
-- world-object tooltips through the hook above: read the tooltip's first line a
-- few times a second while it is showing.
local function ReadTooltip()
    if not (GameTooltip and GameTooltip:IsShown()) then return end
    local line = GameTooltipTextLeft1
    local text = line and line:GetText()
    if not IsSecret(text) and text and text ~= "" then
        hoveredName, hoveredAt, hoveredInWorld = text, GetTime(), MouseOverWorld()
        if OnTooltipRead then OnTooltipRead() end
    end
end
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.25, ReadTooltip) end

-- Other names pools go by in addons' lists (Forever Fishing's nearby pools, for one) -> the
-- game's own name. "Floating" is either floating pool: which one is told by place (FloatingAt).
local ALIASES = {
    ["Floating Debris & Wreckage"] = "Floating",
    ["Whimsyfin School"] = "School of Whimsyfin",
    ["Schools of Tastyfish"] = "School of Tastyfish",
}
local function GameName(name)
    if ALIASES[name] then return ALIASES[name] end
    -- "Deviate Fish School" or "Schools of Deviate Fish" for the game's "School of Deviate Fish".
    local fish = name:match("^(.-) School$") or name:match("^Schools of (.+)$")
    if fish then
        for _, known in pairs(NAMES) do
            if known == "School of " .. fish then return known end
        end
    end
    return name
end

-- Pool name -> node key, for every pool type the addon knows ("floating" for either floating
-- pool). A name the list does not have makes a new type only when it was seen over the world
-- (`inWorld`): the game's own name for the pool, not a label in some window.
local function KeyForName(name, inWorld)
    name = GameName(name)
    if name == "Floating" then return "floating" end
    for _, node in ipairs(FN.nodes) do
        if node.kind == "fish" and node.name == name then return node.key end
    end
    for id, known in pairs(NAMES) do
        if known == name then return "pool_" .. id end
    end
    if inWorld == false then return nil end
    for _, word in ipairs(POOL_WORDS) do
        if name:find(word, 1, true) then
            return "pool_" .. name:lower():gsub("[^%a%d]+", "_")
        end
    end
    return nil
end

-- Which floating pool is at a place on a map: the one with a known spot close by, else the
-- only one that map has; nil when it can't be told.
local function FloatingAt(x, y, mapID)
    local best, bestD, only, count = nil, math.huge, nil, 0
    for _, key in ipairs({ "floating_debris", "floating_wreckage" }) do
        local flat = FN.points[key] and FN.points[key][mapID]
        if flat and #flat > 0 then
            count, only = count + 1, key
            for i = 1, #flat, 2 do
                local d = (flat[i] - x) ^ 2 + (flat[i + 1] - y) ^ 2
                if d < bestD then best, bestD = key, d end
            end
        end
    end
    if bestD < 0.03 ^ 2 then return best end
    if count == 1 then return only end
    return nil
end

-- The last *pool* the cursor was over (other tooltips in between do not erase it): one seen
-- in the world and one named in a window (an addon's list) are kept apart, since the world's
-- is the pool itself and the better guess.
local worldPool, worldPoolAt, listPool, listPoolAt
local function NotePool()
    if not (hoveredName and KeyForName(hoveredName, hoveredInWorld)) then return end
    if hoveredInWorld then
        worldPool, worldPoolAt = hoveredName, hoveredAt
    else
        listPool, listPoolAt = hoveredName, hoveredAt
    end
end

OnTooltipRead = NotePool

-- The pool the player pointed at recently: key and the game's name for it, or nil.
local function HoveredPool()
    NotePool()
    local now = GetTime()
    if worldPool and now - worldPoolAt <= HOVER_WINDOW then
        return KeyForName(worldPool, true), GameName(worldPool)
    elseif listPool and now - listPoolAt <= HOVER_WINDOW then
        return KeyForName(listPool, false), GameName(listPool)
    end
    return nil
end

-- Stand-in pictures for recorded node types the bundled data has no art for.
local NEW_TYPE_ICONS = { fish = "Fish\\Fishhook", herb = "Herb\\peacebloom", ore = "Ore\\copper" }

-- Adds a recorded node type to the node list (once), unticked. `kind` defaults to a pool.
local function EnsureNode(key, name, kind)
    if FN.byKey[key] then return false end
    kind = kind or "fish"
    local node = { key = key, kind = kind, name = name, icon = FN.MEDIA .. NEW_TYPE_ICONS[kind], skill = 0, recorded = true }
    FN.nodes[#FN.nodes + 1] = node
    FN.byKey[key] = node
    FN.points[key] = FN.points[key] or {}
    return true
end

local function HasPointNear(flat, x, y)
    for i = 1, #flat, 2 do
        if math.abs(flat[i] - x) < MERGE and math.abs(flat[i + 1] - y) < MERGE then return true end
    end
    return false
end

-- Names of this addon's own buttons that a gather in combat once took for a node (1.5.6).
local NOT_NODES = { ["Default color"] = true }

-- Moves recorded spots from one type to another (whose saved spots they join), and its tick.
local function MoveRecorded(db, key, into, onlyMap, onlyX, onlyY)
    local from = db.recordedPoints[key]
    if type(from) ~= "table" then return end
    db.recordedPoints[into] = db.recordedPoints[into] or {}
    for mapID, flat in pairs(from) do
        local list = db.recordedPoints[into][mapID] or {}
        db.recordedPoints[into][mapID] = list
        for i = 1, #flat, 2 do
            if not onlyMap or (mapID == onlyMap and flat[i] == onlyX and flat[i + 1] == onlyY) then
                list[#list + 1], list[#list + 2] = flat[i], flat[i + 1]
            end
        end
    end
    if FN.enabled and FN.enabled[key] then FN.enabled[into] = true end
end

-- Types recorded under a name that was not the node's own (a label from an addon's list, or
-- this addon's own button) go to the type they really are, or are dropped when that can't be
-- told. Each spot of "Floating Debris & Wreckage" goes to the floating pool its place has.
local function FixMisnamed(db)
    local misnamed = {}
    for key, info in pairs(db.recordedNodes) do
        local name = type(info) == "table" and info.name
        if name and (NOT_NODES[name] or (info.kind == "fish" and GameName(name) ~= name)) then
            misnamed[#misnamed + 1] = key
        end
    end
    for _, key in ipairs(misnamed) do
        local info = db.recordedNodes[key]
        local real = not NOT_NODES[info.name] and GameName(info.name)
        local keep = false
        if real and real ~= "Floating" and KeyForName(real) == key then
            info.name, keep = real, true -- the right type already, only its name was off
        elseif real == "Floating" then
            for mapID, flat in pairs(db.recordedPoints[key] or {}) do
                for i = 1, #flat, 2 do
                    local into = FloatingAt(flat[i], flat[i + 1], mapID)
                    if into then MoveRecorded(db, key, into, mapID, flat[i], flat[i + 1]) end
                end
            end
        elseif real then
            local into = KeyForName(real)
            if into and into ~= key then
                if not FN.byKey[into] and not db.recordedNodes[into] then
                    db.recordedNodes[into] = { name = real, id = tonumber(into:match("^pool_(%d+)$")), kind = "fish" }
                end
                MoveRecorded(db, key, into)
            end
        end
        if not keep then
            if FN.enabled then FN.enabled[key] = nil end
            db.recordedNodes[key], db.recordedPoints[key] = nil, nil
        end
    end
end

-- Called at login: puts everything recorded in earlier sessions back into the data.
function FN:LoadRecorded()
    local db = FN.db
    if type(db.recordedNodes) ~= "table" then db.recordedNodes = {} end
    if type(db.recordedPoints) ~= "table" then db.recordedPoints = {} end
    FixMisnamed(db)
    -- Herbs once taken for pools (picked soon after a fishing cast) are dropped.
    local herbOrOre = FN.gatherKeyByID or {}
    for key, info in pairs(db.recordedNodes) do
        -- A pool recorded by its object ID is saved as "pool_<id>".
        local poolID = tonumber(key:match("^pool_(%d+)$"))
        local into = info.id and herbOrOre[info.id] or poolID and keyByID[poolID]
        if info.kind == "fish" and info.id and herbOrOre[info.id] then
            db.recordedNodes[key], db.recordedPoints[key] = nil, nil
        elseif (info.kind == "herb" or info.kind == "ore") and not info.id then
            -- A herb or ore known by name alone: the name was whatever was under the cursor, like
            -- a creature killed beside the node (1.5.9 and before; a real node has its ID).
            if FN.enabled then FN.enabled[key] = nil end
            db.recordedNodes[key], db.recordedPoints[key] = nil, nil
        elseif into and into ~= key then
            -- A type recorded as new that the bundled list has since added (Marefoil, Greater
            -- Sagefish School): its spots move to the bundled type, and its tick with them.
            local from = db.recordedPoints[key]
            if type(from) == "table" then
                db.recordedPoints[into] = db.recordedPoints[into] or {}
                for mapID, flat in pairs(from) do
                    local list = db.recordedPoints[into][mapID] or {}
                    db.recordedPoints[into][mapID] = list
                    for i = 1, #flat do list[#list + 1] = flat[i] end
                end
            end
            if FN.enabled and FN.enabled[key] then FN.enabled[into] = true end
            if FN.enabled then FN.enabled[key] = nil end
            db.recordedNodes[key], db.recordedPoints[key] = nil, nil
        end
    end
    for key, info in pairs(db.recordedNodes) do
        EnsureNode(key, info.name or key, info.kind)
    end
    for key, maps in pairs(db.recordedPoints) do
        if FN.points[key] then
            for mapID, flat in pairs(maps) do
                local target = FN.points[key][mapID]
                if not target then
                    target = {}
                    FN.points[key][mapID] = target
                end
                for i = 1, #flat, 2 do
                    if not HasPointNear(target, flat[i], flat[i + 1]) then
                        target[#target + 1] = flat[i]
                        target[#target + 1] = flat[i + 1]
                    end
                end
            end
        end
    end
end

-- Where the pool probably is: a cast's length in front of the player, in map coordinates.
local function PoolPosition()
    local x, y, mapID = HBD:GetPlayerZonePosition()
    if not (x and y and mapID) then return nil end
    local facing = GetPlayerFacing and GetPlayerFacing()
    local width, height = HBD:GetZoneSize(mapID)
    if facing and not IsSecret(facing) and width and height and width > 0 and height > 0 then
        -- Facing 0 is north and turns counter-clockwise; map x runs east, map y runs south.
        x = x - math.sin(facing) * CAST_DISTANCE / width
        y = y - math.cos(facing) * CAST_DISTANCE / height
    end
    return x, y, mapID
end

-- Saves a spot for node `key` (adding the node type first if it is new).
-- `x, y, mapID`: where it is; `kind`: "fish", "herb" or "ore".
local LIST_NAMES = { fish = "Fishing", herb = "Herbalism", ore = "Mining" }
local TYPE_WORDS = { fish = "pool", herb = "herb", ore = "ore" }
local function RecordSpot(key, name, objectID, kind, x, y, mapID)
    local db = FN.db
    -- (a pool's place is worked out from the cast, so it is kept no finer than it is known)
    local steps = kind == "fish" and 1000 or 100000
    x, y = math.floor(x * steps + 0.5) / steps, math.floor(y * steps + 0.5) / steps

    local isNewType, renamed = false, false
    if not FN.byKey[key] then
        if not name then
            local label = kind == "fish" and "Fishing Pool" or UNKNOWNOBJECT or "Unknown Node"
            name = label .. " " .. tostring(objectID or "?")
        end
        db.recordedNodes[key] = { name = name, id = objectID, kind = kind }
        isNewType = EnsureNode(key, name, kind)
        -- Found by gathering it, so it is wanted: ticked straight away.
        if isNewType then
            FN.enabled[key] = true
            if ForeverNodesCharDB and type(ForeverNodesCharDB.known) == "table" then ForeverNodesCharDB.known[key] = true end
        end
    elseif kind ~= "fish" and name and FN.byKey[key].recorded then
        -- A later gather can identify the object even at an already known spot.
        local saved = db.recordedNodes[key]
        if saved and saved.id == objectID and saved.kind == kind and saved.name ~= name then
            saved.name, FN.byKey[key].name = name, name
            renamed = true
        end
    end
    local node = FN.byKey[key]

    local known = FN.points[key][mapID]
    if not known then
        known = {}
        FN.points[key][mapID] = known
    end
    if HasPointNear(known, x, y) then
        if renamed and FN.RefreshOptions then FN:RefreshOptions() end
        Debug(("%s here is already on the map"):format(node.name))
        return
    end
    known[#known + 1] = x
    known[#known + 1] = y

    db.recordedPoints[key] = db.recordedPoints[key] or {}
    local saved = db.recordedPoints[key][mapID]
    if not saved then
        saved = {}
        db.recordedPoints[key][mapID] = saved
    end
    saved[#saved + 1] = x
    saved[#saved + 1] = y

    if isNewType then
        Say(("new %s type recorded: %s. It is ticked in the %s list.")
            :format(TYPE_WORDS[kind] or "node", node.name, LIST_NAMES[kind] or "node"))
    else
        Say(("recorded a new spot for %s."):format(node.name))
    end
    FN:PointsChanged(key)
end

local function RecordPool(key, name, objectID)
    local x, y, mapID = PoolPosition()
    if not x then
        Debug("pool not recorded: the game gave no map position here")
        return
    end
    if key == "floating" then
        -- Named as either floating pool (an addon's list): the one this place has.
        key = FloatingAt(x, y, mapID)
        if not key then
            Debug("pool not recorded: Floating Debris or Floating Wreckage, can't tell which here")
            return
        end
        name = FN.byKey[key].name
    end
    RecordSpot(key, name, objectID, "fish", x, y, mapID)
end

-- The object the fishing loot came out of when it is not the bobber, or nil.
local function LootSourceObject()
    if not (GetNumLootItems and GetLootSourceInfo) then return nil end
    for slot = 1, GetNumLootItems() do
        local guid = GetLootSourceInfo(slot)
        if guid and not IsSecret(guid) then
            Debug("fishing loot source: " .. guid)
            local kind, _, _, _, _, id = strsplit("-", guid)
            id = tonumber(id)
            if kind == "GameObject" and id and id ~= BOBBER then return id end
        elseif guid then
            Debug("fishing loot source is hidden from addons")
        end
    end
    return nil
end

-- Whether the loot window that just opened is a fishing catch. The game's own
-- answer is used when it has one; a recent Fishing cast counts as well, in case
-- this client does not flag fishing loot.
local FISHING_SPELLS = { 7620, 7731, 7732, 18248, 131474 }
local castAt = 0
local function IsFishingSpell(spellID)
    if not spellID or IsSecret(spellID) then return false end
    for _, id in ipairs(FISHING_SPELLS) do
        if id == spellID then return true end
    end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    local fishing = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(7620)
    return name ~= nil and name == fishing
end
-- Where the game can say whether loot is a catch, only its word counts: a herb
-- picked soon after a cast must not be taken for a pool.
local function IsCatch()
    if IsFishingLoot then return IsFishingLoot() and true or false end
    return GetTime() - castAt < CAST_WINDOW
end
local gatherKeyByID -- herb and ore object IDs (filled in below), never recorded as pools

local lastCatchAt = 0
local events = CreateFrame("Frame")
events:RegisterEvent("LOOT_READY")
events:RegisterEvent("LOOT_OPENED")
events:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
events:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
events:SetScript("OnEvent", function(_, event, unit, _, spellID)
    local db = FN.db
    if not (db and db.record) then return end

    if event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then
        if unit == "player" and IsFishingSpell(spellID) then
            castAt = GetTime()
            ReadTooltip() -- the pool is often under the cursor at the moment of the cast
            NotePool()
            local _, pool = HoveredPool()
            Debug("fishing cast seen" .. (pool and (", last pool pointed at: " .. pool) or ""))
        end
        return
    end

    if not IsCatch() then return end
    if GetTime() - lastCatchAt < 2 then return end -- both loot events fire for one catch

    local objectID = LootSourceObject()
    local key, name = HoveredPool()
    if objectID and gatherKeyByID[objectID] then
        Debug("loot came from a herb or vein, not a pool: not recorded as a pool")
    elseif objectID then
        lastCatchAt = GetTime()
        RecordPool(keyByID[objectID] or ("pool_" .. objectID), NAMES[objectID], objectID)
    elseif key then
        lastCatchAt = GetTime()
        Debug("pool taken from the last one pointed at: " .. name)
        RecordPool(key, name, nil)
    else
        Debug("catch not recorded: the loot came from the bobber and no pool was pointed at in the last "
            .. HOVER_WINDOW .. " seconds" .. (hoveredName and (" (last tooltip: " .. hoveredName .. ")") or ""))
    end
    castAt = 0 -- this cast's catch has been dealt with
end)

-- Recording herbs and ore ----------------------------------------------------------
-- When the character picks a herb or mines a vein, the spot they are standing on
-- is saved (gathering needs you within a few yards, so it is accurate). Which
-- node it was comes from the loot's source object, or failing that the name of
-- the node being interacted with or last pointed at. A herb or ore the list does
-- not have yet joins its profession's list, unticked.

local GATHER_WINDOW = 15 -- seconds between the gather cast and its loot window

-- Object ID -> bundled node, for every herb and ore.
local GATHER_IDS = {
    peacebloom = { 1618, 3724, 656160 }, silverleaf = { 1617, 3725, 656161 },
    hyjal_silphium = { 654624 }, tomb_weed = { 694732 }, earthroot = { 1619, 3726 },
    mageroyal = { 1620, 3727 }, briarthorn = { 1621, 3729 }, stranglekelp = { 2045 },
    bruiseweed = { 1622, 3730 }, wild_steelbloom = { 1623 }, grave_moss = { 1628 },
    kingsblood = { 1624 }, nightmare_moss = { 439557 }, liferoot = { 2041 }, fadeleaf = { 2042 },
    goldthorn = { 2046 }, khadgars_whisker = { 2043 }, wintersbite = { 2044 }, firebloom = { 2866 },
    dreamroot = { 439627 }, purple_lotus = { 142140, 180165 }, arthas_tears = { 142141, 176642 },
    sungrass = { 142142, 176636, 180164 }, blindweed = { 142143, 183046 }, ghost_mushroom = { 142144 },
    gromsblood = { 142145, 176637 }, moonroot = { 439810 }, star_lotus = { 439762 },
    golden_sansam = { 176583, 176638, 180167 }, dreamfoil = { 176584, 176639, 180168 },
    mountain_silversage = { 176586, 176640, 180166 }, plaguebloom = { 176587, 176641 },
    icecap = { 176588 }, black_lotus = { 176589 }, demonsage = { 566786 },
    marefoil = { 566788 },
    copper_vein = { 1731, 2055, 3763, 103713, 103714, 562111 }, chunk_of_amber = { 656332 },
    large_chunk_of_amber = { 656333 }, tin_vein = { 1732, 3764, 2054, 103711, 103709 },
    incendicite_mineral_vein = { 1610, 1667 }, silver_vein = { 1733, 105569, 73940 },
    lesser_bloodstone_deposit = { 2653 }, iron_deposit = { 1735, 103710, 103712, 73939 },
    cold_iron_deposit = { 439558 }, indurium_mineral_vein = { 19903 },
    gold_vein = { 1734, 150080, 181109, 73941 }, mithril_deposit = { 2040, 150079, 176645, 123310 },
    fools_gold_vein = { 439628 }, truesilver_deposit = { 2047, 150081, 181108, 123309 },
    dark_iron_deposit = { 165658 }, small_thorium_vein = { 324, 150082, 176643, 123848 },
    starsilver_vein = { 439778 }, greater_moonstone_formation = { 439815 },
    rich_thorium_vein = { 175404, 176644, 177388 }, hakkari_thorium_vein = { 180215 },
    heavy_thorium_vein = { 566779 }, small_obsidian_chunk = { 181068 }, large_obsidian_chunk = { 181069 },
}
gatherKeyByID = {}
for key, ids in pairs(GATHER_IDS) do
    for _, id in ipairs(ids) do gatherKeyByID[id] = key end
end
FN.gatherKeyByID = gatherKeyByID

-- The gathering spell (any rank) -> "herb" or "ore", by its name, as ranks differ.
local function GatherKind(spellID)
    if IsSecret(spellID) or not spellID or not (C_Spell and C_Spell.GetSpellName) then return nil end
    local name = C_Spell.GetSpellName(spellID)
    if not name then return nil end
    if name == C_Spell.GetSpellName(2366) then return "herb" end -- Herb Gathering
    if name == C_Spell.GetSpellName(2575) then return "ore" end  -- Mining
    return nil
end

-- A node of `kind` by its shown name, or nil.
local function GatherKeyForName(name, kind, bundledOnly)
    if not name then return nil end
    for _, node in ipairs(FN.nodes) do
        if node.kind == kind and node.name == name and not (bundledOnly and node.recorded) then return node.key end
    end
    return nil
end

-- Use a localized name only when it belongs to the object we actually looted.
local function GatherName(g, guid, id)
    if g.guid == guid and g.name then return g.name end
    -- Some clients cannot resolve a GameObject by GUID, especially after despawning.
    if UnitNameFromGUID then
        local ok, name = pcall(UnitNameFromGUID, guid)
        if ok and ReadableName(name) then return name end
    end
    if id == tipID and GetTime() - tipAt < GATHER_WINDOW then return tipName end
end

local function GatherType(g, guid, id)
    -- An unverified title can only identify a type already on the list.
    if not id then return GatherKeyForName(g.tooltip, g.kind) end
    local known = gatherKeyByID[id]
    local key = known or ("gather_" .. id)
    local node = FN.byKey[key]
    if node then
        if node.kind ~= g.kind then return nil end
        if not node.recorded then return key end -- keep bundled data as supplied
    end
    local name = GatherName(g, guid, id)
    if not node and not known then
        -- New IDs can belong to a bundled type. Keep distinct discoveries
        -- separate even when their localized names happen to match.
        key = GatherKeyForName(name, g.kind, true) or key
    elseif not node and not name then
        -- No name yet: turn the existing key into a temporary display label.
        name = key:gsub("_", " "):gsub("%f[%a]%a", string.upper)
    end
    return key, name
end

-- The game object the loot came out of, or nil; and whether it came out of something else
-- instead (a creature killed beside the node).
local function LootObject()
    if not (GetNumLootItems and GetLootSourceInfo) then return nil end
    local other = false
    for slot = 1, GetNumLootItems() do
        local guid = GetLootSourceInfo(slot)
        if not IsSecret(guid) and guid then
            if ObjectID(guid) then return guid end
            other = true
        end
    end
    return nil, other
end

local gather -- the gather in progress, including its spellcast GUID when available

local function SameCast(castGUID, spellID)
    if not gather or GetTime() - gather.at >= GATHER_WINDOW then return false end
    if castGUID and gather.castGUID then return castGUID == gather.castGUID end
    return GatherKind(spellID) == gather.kind
end

local function StartGather(kind, castGUID, succeeded)
    local x, y, mapID = HBD:GetPlayerZonePosition()
    if not (x and y and mapID) then
        Debug("gather not recorded: the game gave no map position here")
        return
    end
    local guid = UnitGUID and UnitGUID("softinteract")
    if not ObjectID(guid) then guid = nil end
    local name = guid and ReadableName(UnitName("softinteract"))
    local tooltip = hoveredName and GetTime() - hoveredAt < 10 and hoveredName or nil
    gather = { kind = kind, castGUID = castGUID, succeeded = succeeded, at = GetTime(),
        x = x, y = y, mapID = mapID, name = name, guid = guid, tooltip = tooltip,
        combat = InCombatLockdown and InCombatLockdown() or false }
    Debug(("%s gather seen%s"):format(kind, name and (": " .. name) or ""))
end

local function FinishGather()
    local g = gather
    local looted, other = LootObject()
    if other then
        Debug("loot came from something else than the node: not recorded")
        return -- (the node's own may still come)
    end
    -- If loot arrived first, consume this cast's later success without starting a second gather.
    if g.succeeded then gather = nil else g.looted = true end
    local guid = looted or g.guid
    local id = ObjectID(guid)
    local key, name = GatherType(g, guid, id)
    if not key then
        Debug("gather not recorded: could not tell which node it was" .. (g.combat and " (in combat)" or ""))
        return
    end
    RecordSpot(key, name, id, g.kind, g.x, g.y, g.mapID)
end

local gatherEvents = CreateFrame("Frame")
gatherEvents:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
gatherEvents:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
gatherEvents:RegisterUnitEvent("UNIT_SPELLCAST_INTERRUPTED", "player")
gatherEvents:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
gatherEvents:RegisterUnitEvent("UNIT_SPELLCAST_FAILED_QUIET", "player")
gatherEvents:RegisterEvent("LOOT_READY")
gatherEvents:SetScript("OnEvent", function(_, event, _, castGUID, spellID)
    local db = FN.db
    if not db then return end
    -- Herbs and ore each have their own "record" setting.
    local function Records(kind)
        return (kind == "herb" and db.recordHerb) or (kind == "ore" and db.recordOre) or false
    end
    if event == "LOOT_READY" then
        if gather and not gather.looted and GetTime() - gather.at < GATHER_WINDOW and Records(gather.kind) then
            FinishGather()
        end
        return
    end
    if IsSecret(castGUID) then castGUID = nil end
    local succeeded = event == "UNIT_SPELLCAST_SUCCEEDED"
    if not succeeded and event ~= "UNIT_SPELLCAST_START" then
        -- A failed attempt must not claim the next chest as a herb or vein.
        if SameCast(castGUID, spellID) then gather = nil end
        return
    end
    if succeeded and SameCast(castGUID, spellID) then
        -- Keep the start's target and position until the loot arrives.
        if gather.looted then gather = nil else gather.succeeded = true end
        return
    end
    local kind = GatherKind(spellID)
    if not kind then return end
    -- A new attempt replaces any unfinished one, even if its position is unavailable.
    gather = nil
    if Records(kind) then StartGather(kind, castGUID, succeeded) end
end)
