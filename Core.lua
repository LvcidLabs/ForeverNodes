local ADDON, FN = ...

local HBD = LibStub("HereBeDragons-2.0")

local floor = math.floor

-- Distance (yards) at which the game's own Find Herbs / Find Minerals dots
-- appear on the minimap. Inside it a marker can replace the node picture.
-- Measured in Forever: the dot appears between 189 and 190 yards.
FN.DEFAULT_RANGE = 190

local SHOW_RADIUS = 400 -- wider than the largest minimap view, corners and draw range included
local CELL = 400        -- spatial grid cell size in yards (must be >= SHOW_RADIUS)
local REAPPEAR = 3      -- extra yards before a marker turns back into a picture, so it does not flicker at the edge

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Icons\\"
FN.MEDIA = MEDIA
-- Starts every chat line: the addon's logo (as in the addon list), then its name in gold.
FN.CHAT_ICON = "|T" .. MEDIA .. "icon:0|t "
FN.CHAT_TAG = FN.CHAT_ICON .. "|cffffd100Forever Nodes:|r "
local DISC = MEDIA .. "disc"

-- A ring whose line is `line` px wide at `diameter` px across. The art comes in
-- 16 line weights (ring16 is a solid disc); pick the closest.
local function RingTexture(line, diameter)
    local n = floor(line / (diameter / 2) * 16 + 0.5)
    if n < 1 then n = 1 elseif n > 16 then n = 16 end
    return MEDIA .. "Rings\\ring" .. n
end

-- Draws a ring on `tex`: `radius` to the middle of its line, `width` px thick. Returns how
-- wide it is across (0 when there is nothing to draw).
local function Ring(tex, radius, width, c)
    local across = 2 * radius + width
    if width <= 0 or across <= 0 then
        tex:Hide()
        return 0
    end
    tex:SetTexture(RingTexture(math.min(width, across / 2), across))
    tex:SetSize(across, across)
    tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
    tex:Show()
    return across
end

-- Professions, in display order.
FN.kinds = { "herb", "ore", "fish" }
FN.kindNames = { herb = "Herbalism", ore = "Mining", fish = "Fishing" }
local SKILL_LINES = { herb = 182, ore = 186, fish = 356 }

FN.defaults = {
    range = FN.DEFAULT_RANGE,
    minimap = true,
    worldmap = true,
    minimapShape = "auto", -- "auto" (detected), "round" or "square": where minimap icons stop
    minimapEdge = 95,      -- how far out minimap icons draw, in % of the minimap's radius
    -- How node pictures look, set separately for each map:
    --   size   picture size, px
    --   round  crop every picture to a circle
    --   zoom   how far a round picture is zoomed in
    icons = {
        minimap = { size = 15, round = true, zoom = 1.3 },
        world = { size = 16, round = false, zoom = 1.5 },
    },
    -- Marker for a node inside the tracking range, up to four parts drawn together (bottom to
    -- top): the circle's border, the circle, the dot and the dot's border. Each part is on or
    -- off, takes a color ("prof" the profession's, "difficulty" by your skill, "node" the node
    -- type's own or "custom" its own), and has its own size. Ring radii are from the center to
    -- the middle of the line.
    -- A new install starts on the Circle style (see the style picker, Options.lua): the circle
    -- alone, in each node type's own color.
    dotOn = false,
    dotColorMode = "node",
    dotColor = { 1, 1, 1 },
    dotSize = 4,
    dotEdgeOn = false,
    dotEdgeColorMode = "custom",
    dotEdgeColor = { 0, 0, 0, 0.63 },
    dotEdgeRadius = 2.5, -- just outside the size 4 dot: a 1 wide ring from 2 to 3
    dotEdgeWidth = 1,
    circleOn = true,
    circleColorMode = "node",
    circleColor = { 0, 0, 0 },
    circleRadius = 5.75,
    circleWidth = 1,
    circleEdgeOn = false,
    circleEdgeColorMode = "custom",
    circleEdgeColor = { 0, 0, 0, 0.63 },
    circleEdgeRadius = 6.25,
    circleEdgeWidth = 1,
    -- How nodes look on the world map: "normal" (icons), "dot" (small colored dots) or "dynamic"
    -- (dots zoomed out, growing into icons as the map is zoomed in). Two picks are kept, one for
    -- playing without OpenMap and one with it (used once its auto-set is turned off), so turning
    -- OpenMap on or off never loses either (see FN:WorldMode).
    worldMode = "normal",
    worldModeOpenMap = "dynamic",
    openMapDynamic = true,
    -- World map dots (Dot mode, and Dynamic's zoomed-out dots): "prof" (the profession's color),
    -- "difficulty" (by your skill) or "node" (each node type's own color, FN.NODE_COLORS).
    worldDotColor = "prof",
    worldDotCustom = { 1, 1, 1 }, -- world map dots colored "custom" (apart from the nearby marker's)
    nodeColors = {}, -- node key -> { r, g, b }: colors the player picked over FN.NODE_COLORS
    worldDotSize = 3,
    worldDotBorder = true,
    tone = "auto",   -- the panel's colors: "auto" (follows the interface), "brown" or "dark"
    mapButtonShown = true, -- the node panel's button on the world map
    showAll = true,  -- nodes of professions the character lacks can be ticked and shown on the maps
    onlyTracked = true, -- herbs show only while Find Herbs is on, ore only while Find Minerals is on
    onlyPole = true,    -- fishing pools show only while a fishing pole is equipped
    cutoffs = true,     -- (Lvl sort) a faint line where each untrained rank ends
    azShowBeyond = true, -- (A-Z sort) list nodes beyond the current rank too
    muteAtMax = true,   -- at trained skill 300 the list drops its difficulty colors
    record = true,   -- save the spot of fishing pools the character fishes from
    recordHerb = true, -- save the spot of herbs the character gathers
    recordOre = true,  -- save the spot of veins the character mines
    sort = "level",  -- "level" or "name"
    scale = 1,       -- floating options window scale
    dockScale = 1,   -- docked panel scale (its own, so the two never mix)
    dock = true,     -- the world map button opens the options as a side panel in the quest log's place
    closeWithMap = false, -- closing the map turns the side panel off too (else it is back with the map)
    colors = {
        herb = { 0.435, 0.796, 0.161 }, -- lime
        ore  = { 0.62, 0.71, 0.80 }, -- steel
        fish = { 0.20, 0.90, 0.90 }, -- aqua
    },
}

-- Each node type's own color, for dots colored by node type. Taken from its icon, then spread
-- apart by hand so neighbours in the list (and types sharing an icon) are easy to tell apart;
-- the herbs', ores' and fish pools' picked by hand in game.
local function Hex(h)
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
end
FN.NODE_COLORS = {}
for key, h in pairs({
    peacebloom = "e0d9ba", silverleaf = "8fd843", tomb_weed = "9a9a70", earthroot = "8a632d",
    mageroyal = "c94e44", briarthorn = "67602a", stranglekelp = "acd105", bruiseweed = "838000",
    wild_steelbloom = "e2b163", grave_moss = "6e6d6f", kingsblood = "9900ab", nightmare_moss = "5f446f",
    liferoot = "4230f2", fadeleaf = "9a86c8", goldthorn = "e0a830", khadgars_whisker = "93ba1f",
    wintersbite = "f5ffc0", firebloom = "f43a26", dreamroot = "00c662", purple_lotus = "ae72ff",
    arthas_tears = "7a3ae0", sungrass = "f0cc66", blindweed = "8fd1d8", ghost_mushroom = "a89b9f",
    gromsblood = "e03023", moonroot = "beb5ce", star_lotus = "3be381", golden_sansam = "a39182",
    dreamfoil = "7e8ce5", mountain_silversage = "75d8c3", plaguebloom = "af50e3", icecap = "b2caff",
    black_lotus = "ffffff", demonsage = "d93641", marefoil = "c630e0",
    copper_vein = "c16f1d", chunk_of_amber = "ed9745", large_chunk_of_amber = "ffa24a", tin_vein = "a7b2b0",
    incendicite_mineral_vein = "c7502b", silver_vein = "e3e7ef", lesser_bloodstone_deposit = "8b2e2e",
    iron_deposit = "828b97", cold_iron_deposit = "495171", gold_vein = "f0c820", mithril_deposit = "d7edc3",
    fools_gold_vein = "ad9145", truesilver_deposit = "a9ebef", dark_iron_deposit = "4a484b",
    small_thorium_vein = "54d99f", starsilver_vein = "c5efed", greater_moonstone_formation = "d0c8f0",
    rich_thorium_vein = "13ffa5", heavy_thorium_vein = "0a8154", small_obsidian_chunk = "6c38c0",
    large_obsidian_chunk = "7b20b0",
    firefin_snapper_school = "c98241", oily_blackmouth_school = "5a496f", sagefish_school = "6778d8",
    greater_sagefish_school = "8563d8", stonescale_eel_swarm = "3fb59a", floating_debris = "ffca00",
    floating_wreckage = "ffca00",
}) do FN.NODE_COLORS[key] = Hex(h) end

local db

-- A node type's color: the player's pick, else its own, else its profession's.
function FN:NodeColor(node)
    return db.nodeColors[node.key] or FN.NODE_COLORS[node.key] or db.colors[node.kind] or { 1, 1, 1 }
end
-- The saved color to change for a node type (made from its current color the first time).
function FN:EditNodeColor(node)
    local saved = db.nodeColors[node.key]
    if not saved then
        local c = FN:NodeColor(node)
        saved = { c[1], c[2], c[3] }
        db.nodeColors[node.key] = saved
    end
    return saved
end

-- Node lookup --------------------------------------------------------------

FN.byKey = {}
for _, node in ipairs(FN.nodes) do
    -- The addon's own pictures by their name in Icons; a game icon (Interface\Icons\...) as it is.
    if not node.icon:find("^Interface") then node.icon = MEDIA .. node.icon end
    FN.byKey[node.key] = node
end

-- Node types added in an update (herbs found since, like Marefoil) come ticked for a character
-- that already gathers that kind (has any of its types ticked); a new character starts empty
-- as before. ForeverNodesCharDB.known holds every type the character has had the chance to tick.
local ADDED_LATER = { marefoil = true, greater_sagefish_school = true, stonescale_eel_swarm = true } -- types that came after the list was first remembered
function FN:TickNewNodes()
    local char = ForeverNodesCharDB
    if not char then return end
    if type(char.known) ~= "table" then
        -- First run of this: everything is known except what came after (a new character: all).
        char.known = {}
        local fresh = next(FN.enabled) == nil
        for _, node in ipairs(FN.nodes) do
            if fresh or not ADDED_LATER[node.key] then char.known[node.key] = true end
        end
    end
    local using = {}
    for _, node in ipairs(FN.nodes) do
        if FN.enabled[node.key] then using[node.kind] = true end
    end
    for _, node in ipairs(FN.nodes) do
        if not char.known[node.key] then
            char.known[node.key] = true
            if using[node.kind] then FN.enabled[node.key] = true end
        end
    end
end

-- Character state ------------------------------------------------------------

-- The character's skill in a gathering profession and the profession's icon;
-- nil when it is not known.
function FN:GetSkill(kind)
    local info = FN:GetSkillInfo(kind)
    if info then return info.rank, info.icon end
    return nil
end

-- Everything about a gathering profession the character knows, or nil:
--   rank       trained skill (what ranks and the 300 check go by)
--   max        the current rank's cap (75, 150, 225 or 300)
--   bonus      skill from gear, racials, food... (rankModifier)
--   effective  rank + bonus: what the character can actually gather
--   icon       the profession's icon
function FN:GetSkillInfo(kind)
    if not (GetProfessions and GetProfessionInfo) then return nil end
    local line = SKILL_LINES[kind]
    local slots = { GetProfessions() }
    for i = 1, 6 do
        local index = slots[i]
        if index then
            local _, icon, rank, maxRank, _, _, id, rankModifier = GetProfessionInfo(index)
            if id == line then
                rank = rank or 0
                local bonus = rankModifier or 0
                return { rank = rank, max = maxRank or 0, bonus = bonus, effective = rank + bonus, icon = icon }
            end
        end
    end
    return nil
end

-- Gathering difficulty color for a node needing `need` skill, as the game colors it in
-- Forever: orange from the requirement, yellow from +25, green from +65 (Classic used +50),
-- grey from +100, red below the requirement. `skill` nil (profession not known) is red.
-- Returns r, g, b and a name ("red", "orange", "yellow", "green", "grey").
function FN:DifficultyColor(skill, need)
    if not skill or skill < need then return 1, 0.13, 0.13, "red" end
    local over = skill - need
    if over < 25 then return 1, 0.5, 0.25, "orange" end
    if over < 65 then return 1, 1, 0, "yellow" end
    if over < 100 then return 0.25, 0.75, 0.25, "green" end
    return 0.5, 0.5, 0.5, "grey"
end

-- Forever fishes with the pole in the main hand.
local poleEquipped = false
function FN:PoleEquipped() return poleEquipped end
local function CheckPole()
    local id = GetInventoryItemID("player", INVSLOT_MAINHAND or 16)
    if not id then return false end
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(id)
    local weapon = Enum and Enum.ItemClass and Enum.ItemClass.Weapon or 2
    local pole = Enum and Enum.ItemWeaponSubclass and Enum.ItemWeaponSubclass.Fishingpole or 20
    return classID == weapon and subClassID == pole
end

-- Find Herbs / Find Minerals: which one is on. Each kind is true (tracking on),
-- false (the character has it but it is off) or nil (no such tracking spell, or
-- the game gave no answer); only false hides that kind's nodes.
local TRACK_SPELL = { herb = 2383, ore = 2580 }
local TRACK_ICON = {
    herb = { [133939] = true, ["interface\\icons\\inv_misc_flower_02"] = true },
    ore = { [136025] = true, ["interface\\icons\\spell_nature_earthquake"] = true },
}

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

-- Which tracking kind a tracking entry is, from its spell, icon or name.
local function TrackKind(name, texture, spellID)
    if type(texture) == "string" then texture = texture:lower() end
    for kind, id in pairs(TRACK_SPELL) do
        if spellID == id or (texture and TRACK_ICON[kind][texture])
            or (name and name == SpellName(id)) then
            return kind
        end
    end
end

local tracking = {}
local function ReadTracking()
    local state = {}
    if C_Minimap and C_Minimap.GetNumTrackingTypes and C_Minimap.GetTrackingInfo then
        for i = 1, C_Minimap.GetNumTrackingTypes() or 0 do
            local name, texture, active, spellID
            local info = C_Minimap.GetTrackingInfo(i)
            if type(info) == "table" then
                name, texture, active, spellID = info.name, info.texture, info.active, info.spellID
            else
                local _
                name, texture, active, _, _, spellID = C_Minimap.GetTrackingInfo(i)
            end
            -- Protected ("secret") values can't be read by addons: such an entry counts as
            -- unknown, which never hides anything.
            local secret = issecretvalue and (issecretvalue(name) or issecretvalue(texture)
                or issecretvalue(active) or issecretvalue(spellID))
            local ok, kind = false, nil
            if not secret then ok, kind = pcall(TrackKind, name, texture, spellID) end
            if ok and kind then state[kind] = active and true or false end
        end
    elseif GetTrackingTexture then
        -- Older clients: one tracking at a time, known only by its icon.
        local on = TrackKind(nil, GetTrackingTexture())
        for kind, id in pairs(TRACK_SPELL) do
            if IsPlayerSpell and IsPlayerSpell(id) then state[kind] = (on == kind) end
        end
    end
    return state
end

-- Re-reads tracking; true when it changed.
local function UpdateTracking()
    local state = ReadTracking()
    local changed = state.herb ~= tracking.herb or state.ore ~= tracking.ore
    tracking = state
    return changed
end

-- Which gathering professions this character has. True when that changed.
local learned = {}
local function UpdateLearned()
    local changed = false
    for _, kind in ipairs(FN.kinds) do
        local has = FN:GetSkillInfo(kind) ~= nil
        if has ~= learned[kind] then
            learned[kind] = has
            changed = true
        end
    end
    return changed
end

-- Whether a ticked node type is shown right now.
local function Showable(node)
    -- Ticks for an unlearned profession are kept, but rest while the option is off.
    if not db.showAll and not learned[node.kind] then return false end
    -- Pools have no tracking spell: they show while a pole is in hand.
    if node.kind == "fish" then return poleEquipped or not db.onlyPole end
    if db.onlyTracked and tracking[node.kind] == false then return false end
    return true
end

-- Each border can stand alone. The Dot slider also goes all the way down to zero.
local function HasMarker(s)
    return (s.circleOn and s.circleWidth > 0) or (s.circleEdgeOn and s.circleEdgeWidth > 0)
        or (s.dotOn and s.dotSize > 0) or (s.dotEdgeOn and s.dotEdgeWidth > 0)
end

-- The in-range marker, drawn on `f` (a pin, or the settings' preview), which holds the
-- textures halo (circle), inner (the circle's border), mark (dot) and edge (the dot's
-- border). `color` is the profession's color, `nodeColor` the node type's and `skillColor`
-- the node's difficulty for your skill (parts colored "node" or "difficulty" fall back to `color`). Sizes `f` to its largest part. `s` is the set of
-- marker settings to draw (the saved ones when left out; the style picker passes its own).
function FN:DrawMarker(f, color, s, nodeColor, skillColor)
    local db = s or db
    f.bg:Hide()
    f.icon:Hide()
    local whole = 1
    local function Grow(d) if d > whole then whole = d end end
    -- "node": the node type's own color (`nodeColor`, falling back to the profession's).
    local function Pick(mode, own)
        if mode == "custom" then return own end
        if mode == "node" then return nodeColor or color end
        if mode == "difficulty" then return skillColor or color end
        return color
    end

    -- Circle, with its border underneath.
    if db.circleOn then
        Grow(Ring(f.halo, db.circleRadius, db.circleWidth, Pick(db.circleColorMode, db.circleColor)))
    else
        f.halo:Hide()
    end
    if db.circleEdgeOn then
        Grow(Ring(f.inner, db.circleEdgeRadius, db.circleEdgeWidth, Pick(db.circleEdgeColorMode, db.circleEdgeColor)))
    else
        f.inner:Hide()
    end

    -- Dot, and its border on top of it.
    if db.dotOn and db.dotSize > 0 then
        local c = Pick(db.dotColorMode, db.dotColor)
        f.mark:SetTexture(DISC)
        f.mark:SetSize(db.dotSize, db.dotSize)
        f.mark:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        f.mark:Show()
        Grow(db.dotSize)
    else
        f.mark:Hide()
    end
    if db.dotEdgeOn then
        Grow(Ring(f.edge, db.dotEdgeRadius, db.dotEdgeWidth, Pick(db.dotEdgeColorMode, db.dotEdgeColor)))
    else
        f.edge:Hide()
    end
    f:SetSize(whole, whole)
end

-- Gives `f` the marker's textures, bottom to top: the circle's border, circle, dot, the
-- dot's border.
function FN:MarkerTextures(f)
    f.inner = f:CreateTexture(nil, "BORDER", nil, 0)
    f.halo = f:CreateTexture(nil, "BORDER", nil, 1)
    f.mark = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.edge = f:CreateTexture(nil, "OVERLAY")
    for _, t in ipairs({ f.inner, f.halo, f.mark, f.edge }) do t:SetPoint("CENTER") end
end

-- Pin frames (shared by minimap and world map) -------------------------------

local pool = {}

-- Each profession's effective skill, looked up at most once a second (every dot asks).
local skillAt, skillOf = -1, {}
local function EffectiveSkill(kind)
    local now = GetTime()
    if now - skillAt > 1 then
        skillAt = now
        for _, k in ipairs(FN.kinds) do
            local info = FN:GetSkillInfo(k)
            skillOf[k] = info and info.effective or false
        end
    end
    return skillOf[kind] or nil
end

-- A world map dot: the profession's color, or the node's difficulty for your skill (a node
-- without a skill level, or a profession you lack, keeps the profession's color).
local DOT_EDGE = { 0, 0, 0, 0.7 }
local function StyleDot(pin, size, border, colorMode)
    local node = pin.node
    local c = colorMode == "node" and FN:NodeColor(node)
        or colorMode == "custom" and db.worldDotCustom or db.colors[node.kind]
    local r, g, b = c[1], c[2], c[3]
    if colorMode == "difficulty" and node.skill and node.skill > 0 then
        local skill = EffectiveSkill(node.kind)
        if skill then r, g, b = FN:DifficultyColor(skill, node.skill) end
    end
    pin.bg:Hide()
    pin.icon:Hide()
    pin.halo:Hide()
    pin.inner:Hide()
    pin.mark:SetTexture(DISC)
    pin.mark:SetSize(size, size)
    pin.mark:SetVertexColor(r, g, b, 1)
    pin.mark:Show()
    local whole = size
    if border then
        whole = Ring(pin.edge, size / 2 + 0.5, 1, DOT_EDGE)
    else
        pin.edge:Hide()
    end
    -- A little larger than it looks, so it is easy to hover.
    local hit = math.max(whole, 10)
    pin:SetSize(hit, hit)
end

-- Applies the current look: picture (plain or round), in-range marker, or world map dot.
local function StylePin(pin)
    local node = pin.node
    if pin.near and HasMarker(db) then
        local skillColor
        if node.skill and node.skill > 0 and (db.circleColorMode == "difficulty" or db.dotColorMode == "difficulty"
            or db.circleEdgeColorMode == "difficulty" or db.dotEdgeColorMode == "difficulty") then
            local skill = EffectiveSkill(node.kind)
            if skill then
                local r, g, b = FN:DifficultyColor(skill, node.skill)
                skillColor = { r, g, b }
            end
        end
        FN:DrawMarker(pin, db.colors[node.kind], nil, FN:NodeColor(node), skillColor)
        return
    end
    local iconSize
    local mode = pin.where == "world" and FN:WorldMode() or "normal"
    if mode == "dynamic" then
        -- Set by `dynamic` below from the map's zoom: zoomed out, a small plain dot; zoomed in,
        -- the node's icon, growing as the map is zoomed further in.
        local mul = (pin.dynMul or 1) * (pin.dynBoost or 1) -- (the hover circle grows nodes under the cursor)
        local size = pin.dynSize or 0
        if size < 0.5 then
            -- Zoomed too far out: not drawn at all (and too small to hover).
            pin.bg:Hide(); pin.icon:Hide(); pin.mark:Hide(); pin.edge:Hide(); pin.halo:Hide(); pin.inner:Hide()
            pin:SetSize(0.1, 0.1)
            return
        end
        if pin.dynDot ~= false then
            StyleDot(pin, math.max(1, size * mul), false, db.worldDotColor)
            return
        end
        iconSize = size * mul
    elseif mode == "dot" then
        StyleDot(pin, db.worldDotSize, db.worldDotBorder, db.worldDotColor)
        return
    end

    local look = db.icons[pin.where] or db.icons.minimap
    iconSize = iconSize or look.size
    pin:SetSize(iconSize, iconSize)
    pin.mark:Hide()
    pin.edge:Hide()
    pin.halo:Hide()
    pin.inner:Hide()
    pin.icon:SetTexture(node.icon)
    pin.icon:Show()
    if look.round then
        local inset = (1 - 1 / look.zoom) / 2
        pin.icon:SetTexCoord(inset, 1 - inset, inset, 1 - inset)
        if not pin.masked then
            pin.icon:AddMaskTexture(pin.mask)
            pin.masked = true
        end
        pin.bg:Show()
    else
        pin.icon:SetTexCoord(0, 1, 0, 1)
        if pin.masked then
            pin.icon:RemoveMaskTexture(pin.mask)
            pin.masked = false
        end
        pin.bg:Hide()
    end
end

local function NewPin(parent)
    local pin = CreateFrame("Frame", nil, parent)
    -- Purely visual: hovering and clicking go straight through to the minimap / map.
    pin:EnableMouse(false)

    pin.bg = pin:CreateTexture(nil, "BACKGROUND")
    pin.bg:SetAllPoints()
    pin.bg:SetTexture(DISC)
    pin.bg:SetVertexColor(0.05, 0.05, 0.05, 0.9)

    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetAllPoints()

    pin.mask = pin:CreateMaskTexture()
    pin.mask:SetAllPoints(pin.icon)
    pin.mask:SetTexture(DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")

    FN:MarkerTextures(pin) -- the in-range marker
    return pin
end

-- For the previews: the game's own gold node dot, at its size on the minimap, under the marker
-- (the game always draws it beneath ours).
FN.GOLD_DOT_SIZE = 10
function FN:NewMarkerSample(parent, node)
    local f = NewPin(parent)
    f:SetPoint("CENTER")
    f.node, f.where = node, "minimap"
    f.goldDot = f:CreateTexture(nil, "BACKGROUND")
    f.goldDot:SetTexture(FN.MEDIA .. "gold_dot")
    f.goldDot:SetSize(FN.GOLD_DOT_SIZE, FN.GOLD_DOT_SIZE)
    f.goldDot:SetPoint("CENTER")
    return f
end

-- Both previews use the minimap picture settings when all the marker parts are off.
-- The settings preview cycles through colors. The style picker uses the sample node's.
function FN:DrawMarkerSample(f, settings, color)
    if HasMarker(settings or db) then
        f.goldDot:Show()
        FN:DrawMarker(f, color or db.colors[f.node.kind], settings, color or FN:NodeColor(f.node), color)
    else
        f.goldDot:Hide()
        StylePin(f)
    end
end

-- `where` is "minimap" or "world": each map has its own picture settings.
local function AcquirePin(node, where, near)
    local pin = table.remove(pool) or NewPin(UIParent)
    pin.node = node
    pin.where = where
    pin.near = near or false
    pin.dynSize, pin.dynMul, pin.dynDot, pin.dynBoost = nil, nil, nil, 1 -- dynamic mode: set once the map shows the pin
    -- World map icons can show a tooltip: hover only, clicks still reach the map.
    -- Minimap icons never take the mouse.
    local hover = where == "world" and FN:TipCfg("world").on and pin.EnableMouseMotion ~= nil
    if hover then
        pin:EnableMouseMotion(true)
        if pin.SetMouseClickEnabled then pin:SetMouseClickEnabled(false) end
        pin:SetScript("OnEnter", function(self) if FN.ShowWorldTip then FN:ShowWorldTip(self) end end)
        pin:SetScript("OnLeave", function() GameTooltip:Hide() end)
    else
        pin:EnableMouse(false)
        pin:SetScript("OnEnter", nil)
        pin:SetScript("OnLeave", nil)
    end
    StylePin(pin)
    return pin
end

local function ReleasePin(pin)
    pin:Hide()
    pin:ClearAllPoints()
    pin:SetParent(UIParent)
    pin:SetScale(1) -- (world map icons are scaled with the map: see PlaceWorldPins)
    pin.node, pin.mapX, pin.mapY = nil, nil, nil
    pool[#pool + 1] = pin
end

local function SetNear(pin, near)
    if pin.near ~= near then
        -- Keep the distance state even with markers off, so Restyle can switch them on in place.
        pin.near = near
        if HasMarker(db) then StylePin(pin) end
    end
end

-- World-coordinate index of the enabled nodes ------------------------------

local worldCache = {} -- [key] = { point, ... }; point = { x, y, inst, node }
local grid = {}       -- [instanceID][cellKey] = { point, ... }
local active = {}     -- [point] = minimap pin currently shown

local function CellKey(cx, cy)
    return (cx + 1000) * 4096 + (cy + 1000)
end

local function WorldPoints(key)
    local list = worldCache[key]
    if list then return list end
    list = {}
    local node = FN.byKey[key]
    for mapID, flat in pairs(FN.points[key]) do
        for i = 1, #flat, 2 do
            local x, y, inst = HBD:GetWorldCoordinatesFromZone(flat[i], flat[i + 1], mapID)
            if x and y and inst then
                list[#list + 1] = { x = x, y = y, inst = inst, node = node }
            end
        end
    end
    worldCache[key] = list
    return list
end

local function ClearMinimap()
    for point, pin in pairs(active) do
        ReleasePin(pin)
        active[point] = nil
    end
end

local function RebuildGrid()
    ClearMinimap()
    wipe(grid)
    for _, node in ipairs(FN.nodes) do
        if FN.enabled[node.key] and Showable(node) then
            local list = WorldPoints(node.key)
            for i = 1, #list do
                local point = list[i]
                local cells = grid[point.inst]
                if not cells then
                    cells = {}
                    grid[point.inst] = cells
                end
                local key = CellKey(floor(point.x / CELL), floor(point.y / CELL))
                local cell = cells[key]
                if not cell then
                    cell = {}
                    cells[key] = cell
                end
                cell[#cell + 1] = point
            end
        end
    end
end

-- Minimap placement ------------------------------------------------------------
-- Minimap icons are placed here rather than by the pin library, whose cut-off is
-- fixed at 90% of the radius and which only knows the shape minimap addons report.

-- OpenMap - MiniMap fades the terrain and keeps other addons' children of Minimap
-- visible. Give it one stable child to find at login, before any pins are added.
-- The pins themselves can then move between maps without carrying that fade setting.
local minimapLayer = CreateFrame("Frame", nil, Minimap)
minimapLayer:SetPoint("CENTER")
minimapLayer:SetSize(1, 1)
minimapLayer:EnableMouse(false)

-- The minimap's shape. Minimap addons may report it with GetMinimapShape(); many
-- (EllesmereUI among them) only swap the minimap's mask, so the mask is watched too.
local SHAPES = {
    -- which quarters are round: { upper-left, lower-left, upper-right, lower-right }
    ROUND                   = { true,  true,  true,  true },
    SQUARE                  = { false, false, false, false },
    ["CORNER-TOPLEFT"]      = { true,  false, false, false },
    ["CORNER-TOPRIGHT"]     = { false, false, true,  false },
    ["CORNER-BOTTOMLEFT"]   = { false, true,  false, false },
    ["CORNER-BOTTOMRIGHT"]  = { false, false, false, true },
    ["SIDE-LEFT"]           = { true,  true,  false, false },
    ["SIDE-RIGHT"]          = { false, false, true,  true },
    ["SIDE-TOP"]            = { true,  false, true,  false },
    ["SIDE-BOTTOM"]         = { false, true,  false, true },
    ["TRICORNER-TOPLEFT"]   = { true,  true,  true,  false },
    ["TRICORNER-TOPRIGHT"]  = { true,  false, true,  true },
    ["TRICORNER-BOTTOMLEFT"] = { true,  true,  false, true },
    ["TRICORNER-BOTTOMRIGHT"] = { false, true,  true,  true },
}
local ROUND_MASKS = {
    [186178] = true, -- Textures\MinimapMask, the game's own
    ["textures\\minimapmask"] = true,
    ["interface\\charactersheet\\tempportraitalphamask"] = true,
    ["interface\\characterframe\\tempportraitalphamask"] = true,
}
local maskShape -- "ROUND" / "SQUARE" from the last mask set on the minimap, if any
if Minimap and Minimap.SetMaskTexture then
    hooksecurefunc(Minimap, "SetMaskTexture", function(_, mask)
        if type(mask) == "string" then mask = mask:lower():gsub("/", "\\") end
        maskShape = ROUND_MASKS[mask] and "ROUND" or "SQUARE"
    end)
end

-- The detected shape's name, for the options ("ROUND", "SQUARE" or a corner shape).
function FN:DetectedMinimapShape()
    local reported = GetMinimapShape and GetMinimapShape()
    if reported and SHAPES[reported] then return reported end
    return maskShape or "ROUND"
end

local function CurrentShape()
    if db.minimapShape == "round" then return SHAPES.ROUND end
    if db.minimapShape == "square" then return SHAPES.SQUARE end
    return SHAPES[FN:DetectedMinimapShape()]
end

local OUTDOOR_RADIUS = { [0] = 233 + 1/3, 200, 166 + 2/3, 133 + 1/3, 100, 66 + 2/3 } -- yards, by zoom
local function ViewRadius()
    if C_Minimap and C_Minimap.GetViewRadius then return C_Minimap.GetViewRadius() end
    return OUTDOOR_RADIUS[Minimap:GetZoom()] or OUTDOOR_RADIUS[0]
end

-- Moves every minimap icon to where it belongs; hides the ones past the draw range.
-- Runs every frame, but only does work when the view changed.
local lastX, lastY, lastFacing, lastRadius, lastW, lastH, lastShape, lastEdge
local placeDirty = true
local function PlaceMinimapPins()
    local px, py = HBD:GetPlayerWorldPosition()
    if not px then return end
    local rotate = GetCVar("rotateMinimap") == "1"
    local facing = rotate and GetPlayerFacing() or 0
    if not facing then return end
    local radius = ViewRadius()
    local w, h = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
    local shape, edge = CurrentShape(), db.minimapEdge / 100
    if not placeDirty and px == lastX and py == lastY and facing == lastFacing and radius == lastRadius
        and w == lastW and h == lastH and shape == lastShape and edge == lastEdge then
        return
    end
    placeDirty = false
    lastX, lastY, lastFacing, lastRadius, lastW, lastH, lastShape, lastEdge = px, py, facing, radius, w, h, shape, edge
    if not radius or radius <= 0 or w <= 0 or h <= 0 then return end

    local s, c = math.sin(facing), math.cos(facing)
    local edge2 = edge * edge
    for point, pin in pairs(active) do
        local dx, dy = px - point.x, py - point.y
        if rotate then dx, dy = dx * c - dy * s, dx * s + dy * c end
        dx, dy = dx / radius, dy / radius
        local quarter = (dx < 0 and 1 or 3) + (dy < 0 and 0 or 1)
        local inside
        if shape[quarter] then
            inside = dx * dx + dy * dy <= edge2
        else
            inside = math.max(math.abs(dx), math.abs(dy)) <= edge
        end
        if inside then
            pin:ClearAllPoints()
            pin:SetPoint("CENTER", Minimap, "CENTER", dx * w, -dy * h)
            pin:Show()
        else
            pin:Hide()
        end
    end
end

-- Minimap tooltips -----------------------------------------------------------
-- The game's own minimap tooltip no longer lets addons read which herb or vein a
-- yellow dot is, so it is worked out from where the cursor is: the known spawn
-- points (of every herb and ore, whether ticked or not) right under it.

local tipGrid -- [instanceID][cellKey] = { point, ... }, every herb and ore spawn point

local function TipGrid()
    if tipGrid then return tipGrid end
    tipGrid = {}
    for _, node in ipairs(FN.nodes) do
        if node.kind ~= "fish" and node.skill and node.skill > 0 then
            local list = WorldPoints(node.key)
            for i = 1, #list do
                local point = list[i]
                local cells = tipGrid[point.inst]
                if not cells then
                    cells = {}
                    tipGrid[point.inst] = cells
                end
                local key = CellKey(floor(point.x / CELL), floor(point.y / CELL))
                local cell = cells[key]
                if not cell then
                    cell = {}
                    cells[key] = cell
                end
                cell[#cell + 1] = point
            end
        end
    end
    return tipGrid
end

-- The herb and vein types with a spawn point within `reach` px of the cursor on the minimap,
-- as { node = distance in px, ... }. Only kinds that have dots count (see below). nil when
-- the minimap view can't be worked out.
function FN:MinimapNodesNearCursor(reach)
    local px, py, inst = HBD:GetPlayerWorldPosition()
    if not (px and py and inst) or IsInInstance() then return nil end
    local rotate = GetCVar("rotateMinimap") == "1"
    local facing = rotate and GetPlayerFacing() or 0
    if not facing then return nil end
    local radius = ViewRadius()
    local w, h = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    if not (radius and radius > 0 and w > 0 and h > 0 and mx and scale and scale > 0) then return nil end

    -- The cursor in the same terms the icons are placed in (see PlaceMinimapPins).
    local cx, cy = GetCursorPosition()
    local ndx, ndy = (cx / scale - mx) / w, -(cy / scale - my) / h
    -- The world spot under the cursor, to find the grid cells to look in.
    local s, c = math.sin(facing), math.cos(facing)
    local wx, wy = ndx * radius, ndy * radius
    if rotate then wx, wy = wx * c + wy * s, -wx * s + wy * c end
    local tx, ty = px - wx, py - wy

    local cells = TipGrid()[inst]
    if not cells then return nil end
    local near, reach2 = {}, reach * reach
    -- Which kinds have dots: the ones being tracked. Where the game gives no tracking answer
    -- for a kind (the character lacks that tracking spell), the character must at least know
    -- the profession, or e.g. veins would be matched while only herbs show.
    local shown = {}
    for _, kind in ipairs({ "herb", "ore" }) do
        if tracking[kind] == nil then shown[kind] = FN:GetSkillInfo(kind) ~= nil
        else shown[kind] = tracking[kind] end
    end
    local gx, gy = floor(tx / CELL), floor(ty / CELL)
    for ix = gx - 1, gx + 1 do
        for iy = gy - 1, gy + 1 do
            local cell = cells[CellKey(ix, iy)]
            if cell then
                for i = 1, #cell do
                    local point = cell[i]
                    local node = point.node
                    if shown[node.kind] then
                        local dx, dy = px - point.x, py - point.y
                        if rotate then dx, dy = dx * c - dy * s, dx * s + dy * c end
                        local ox, oy = (dx / radius - ndx) * w, (dy / radius - ndy) * h
                        local d = ox * ox + oy * oy
                        if d <= reach2 and (not near[node] or d < near[node]) then near[node] = d end
                    end
                end
            end
        end
    end
    for node, d in pairs(near) do near[node] = math.sqrt(d) end
    return near
end

-- Minimap --------------------------------------------------------------------

local function UpdateMinimap()
    local px, py, inst = HBD:GetPlayerWorldPosition()
    local on = db.minimap and px and py and inst and not IsInInstance()

    local range = db.range
    local hide2 = range * range
    local back2 = (range + REAPPEAR) * (range + REAPPEAR)
    local show2 = SHOW_RADIUS * SHOW_RADIUS

    -- Drop icons that fell out of view; swap picture <-> marker at the tracking range.
    for point, pin in pairs(active) do
        local keep = false
        if on and point.inst == inst then
            local dx, dy = point.x - px, point.y - py
            local d2 = dx * dx + dy * dy
            keep = d2 < show2
            if keep then SetNear(pin, d2 < (pin.near and back2 or hide2)) end
        end
        if not keep then
            ReleasePin(pin)
            active[point] = nil
        end
    end

    if not on then return end
    local cells = grid[inst]
    if not cells then return end

    local cx, cy = floor(px / CELL), floor(py / CELL)
    for ix = cx - 1, cx + 1 do
        for iy = cy - 1, cy + 1 do
            local cell = cells[CellKey(ix, iy)]
            if cell then
                for i = 1, #cell do
                    local point = cell[i]
                    if not active[point] then
                        local dx, dy = point.x - px, point.y - py
                        local d2 = dx * dx + dy * dy
                        if d2 < show2 then
                            local pin = AcquirePin(point.node, "minimap", d2 < hide2)
                            pin:SetParent(minimapLayer)
                            pin:SetFrameLevel(Minimap:GetFrameLevel() + 5)
                            pin:Hide() -- placed (and shown, if inside the draw range) next frame
                            active[point] = pin
                            placeDirty = true
                        end
                    end
                end
            end
        end
    end
end

-- World map ------------------------------------------------------------------

local mapPins = {}
FN.mapPins = mapPins -- for the world map tooltip (Tooltips.lua)
local mapRefreshQueued = false

-- The icons sit on a layer of our own on the map's canvas (the part of the map that zooms and
-- pans), not in the game's pin system: the game goes through every one of its pins each time the
-- map zooms, pans or resizes, which with a few hundred nodes on a map took most of a second on a
-- quest log toggle and slowed zooming. On the canvas they pan with the map by themselves; on a
-- zoom or resize only their size and place are set again, the way the game sets its own pins
-- (same size on screen as before: the game's pin scale, 1 to 1.2 from zoomed out to zoomed in,
-- times its global pin scale). Works the same under OpenMap, which keeps the game's canvas.
local layer -- the layer, made on the first map open
local placed = {} -- what the icons were last placed for: canvas size, scale, zoom, pin scale

local function WorldLayer()
    local map = WorldMapFrame
    local canvas = map.GetCanvas and map:GetCanvas()
    if not canvas then return nil end
    if not layer then
        layer = CreateFrame("Frame", nil, canvas)
        layer:EnableMouse(false)
    end
    if layer:GetParent() ~= canvas then layer:SetParent(canvas) end
    layer:ClearAllPoints()
    layer:SetAllPoints(canvas)
    -- Among the map's own pins where they were: the level of the game's area markers. With
    -- OpenMap's stitched map, above its art, which it draws on the same canvas (two over the
    -- top of it, as OpenMap lifts other add-ons' canvas frames: a shade sits at the top itself).
    -- Not changed during a fight (OpenMap keeps the map's levels as they are then too).
    if not InCombatLockdown() then
        local levels = map.GetPinFrameLevelsManager and map:GetPinFrameLevelsManager()
        local ok, level = pcall(function() return levels:GetValidFrameLevel("PIN_FRAME_LEVEL_AREA_POI") end)
        if not (ok and type(level) == "number") then level = nil end
        local api = _G.OpenMapAPI
        local okTop, artTop = pcall(function() return api and api.ArtTopLevel and api.ArtTopLevel() end)
        if okTop and type(artTop) == "number" then level = math.max(level or 0, artTop + 2) end
        if level then layer:SetFrameLevel(math.min(level, 9900)) end
    end
    return layer
end

-- Sets every icon's size and place for the canvas as it is now; only when that changed, unless
-- `force`. True when it did.
local function PlaceWorldPins(force)
    local map = WorldMapFrame
    if not (layer and map and map:IsShown() and #mapPins > 0) then return false end
    local w, h = layer:GetSize()
    local scale = map.GetCanvasScale and map:GetCanvasScale() or 1
    local zoom = map.GetCanvasZoomPercent and map:GetCanvasZoomPercent() or 0
    local global = map.GetGlobalPinScale and map:GetGlobalPinScale() or 1
    if not (w and h and w > 0 and scale and scale > 0) then return false end
    zoom = math.max(0, math.min(1, zoom or 0))
    if not force and placed.w == w and placed.h == h and placed.scale == scale and placed.zoom == zoom
        and placed.global == global then
        return false
    end
    placed.w, placed.h, placed.scale, placed.zoom, placed.global = w, h, scale, zoom, global
    local s = (1 / scale) * (1 + 0.2 * zoom) * (global or 1)
    for i = 1, #mapPins do
        local pin = mapPins[i]
        pin:SetScale(s)
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", layer, "TOPLEFT", w * pin.mapX / s, -h * pin.mapY / s)
    end
    return true
end

local function RefreshWorldMapNow()
    mapRefreshQueued = false
    for i = #mapPins, 1, -1 do
        ReleasePin(mapPins[i])
        mapPins[i] = nil
    end

    FN.dynamicDirty = true -- new pins: dynamic mode looks at them all again
    if not (db and db.worldmap and WorldMapFrame and WorldMapFrame:IsShown()) then return end
    local mapID = WorldMapFrame:GetMapID()
    if not mapID then return end
    local into = WorldLayer()
    if not into then return end

    for _, node in ipairs(FN.nodes) do
        -- Same rules as the minimap (pole for pools, tracking for herbs and ore).
        if FN.enabled[node.key] and Showable(node) then
            local flat = FN.points[node.key][mapID]
            if flat then
                for i = 1, #flat, 2 do
                    local pin = AcquirePin(node, "world")
                    pin.mapX, pin.mapY = flat[i], flat[i + 1]
                    pin:SetParent(into)
                    pin:SetFrameLevel(into:GetFrameLevel() + 1)
                    pin:Show()
                    mapPins[#mapPins + 1] = pin
                end
            end
        end
    end
    PlaceWorldPins(true)
    into:Show()
end

-- Opening the map fires several events at once; collapse them into one refresh.
local function QueueWorldMapRefresh()
    if mapRefreshQueued then return end
    mapRefreshQueued = true
    C_Timer.After(0, RefreshWorldMapNow)
end

-- Another map: the icons go at once (they belong to the old one), and come back for the new one
-- with the refresh.
local function OnWorldMapChanged()
    if layer then layer:Hide() end
    QueueWorldMapRefresh()
end

-- Dynamic mode: node sizes follow the map's zoom, measured as how much ground one unit on screen
-- covers (yards, from each map's real size). That is the same on Blizzard's map and OpenMap's,
-- whichever map is showing underneath. The sizes were picked by eye at each zoom (recorded in
-- game), and blended between: icons zoomed in, shrinking to dots, then nothing zoomed further
-- out. Fixed, no settings.
local DYN_CURVE = { -- { yards per unit, size } from zoomed in to zoomed out
    { 1.34, 23 }, { 1.68, 22.5 }, { 2.10, 20 }, { 2.62, 20 }, { 3.27, 19 }, { 4.09, 16.5 },
    { 5.12, 10 }, { 6.40, 6 }, { 8.00, 4 }, { 9.99, 2 }, { 12.49, 0 },
}
local DYN_DOT_UNDER = 4 -- below this size a node is a plain dot, at 4 and up its icon

-- A map's width in yards. Some maps (Forever's Mount Hyjal) have no size the map library can
-- work out: then from where the map sits on its parent (when it does), or a typical zone's width,
-- so dynamic mode still sizes nodes there instead of hiding them.
local TYPICAL_ZONE_YARDS = 3500
local zoneYards = {}
local function ZoneYards(mapID)
    if zoneYards[mapID] then return zoneYards[mapID] end
    local yards = HBD:GetZoneSize(mapID)
    if not (yards and yards > 0) and C_Map and C_Map.GetMapInfo and C_Map.GetMapRectOnMap then
        local id = mapID
        for _ = 1, 4 do
            local info = C_Map.GetMapInfo(id)
            local parent = info and info.parentMapID
            if not parent or parent == 0 then break end
            local parentYards = HBD:GetZoneSize(parent)
            if parentYards and parentYards > 0 then
                local ok, left, right = pcall(C_Map.GetMapRectOnMap, mapID, parent)
                if ok and left and right and right > left and right - left < 1 then yards = (right - left) * parentYards end
                break
            end
            id = parent
        end
    end
    if not (yards and yards > 0) then
        -- Only a zone gets the typical width; a world or continent view keeps having none.
        local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
        if not (info and info.mapType and info.mapType >= 3) then return nil end
        yards = TYPICAL_ZONE_YARDS
    end
    zoneYards[mapID] = yards
    return yards
end

-- Yards of ground per UI unit on screen for the open map, or nil when it can't be worked out.
local function YardsPerUnit(map)
    local canvas = map.GetCanvas and map:GetCanvas()
    local mapID = map.GetMapID and map:GetMapID()
    if not (canvas and mapID) then return nil end
    local yards = ZoneYards(mapID)
    local width = canvas:GetWidth()
    if not (yards and yards > 0 and width and width > 0) then return nil end
    local onScreen = width * canvas:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return onScreen > 0 and yards / onScreen or nil
end

-- The size for `y` yards per unit (0: not shown), blended between the curve's points on a log
-- scale, as zoom steps feel even.
local function DynamicSize(y)
    local first, last = DYN_CURVE[1], DYN_CURVE[#DYN_CURVE]
    if not y then return last[2] end
    if y <= first[1] then return first[2] end
    if y >= last[1] then return last[2] end
    for i = 2, #DYN_CURVE do
        local a, b = DYN_CURVE[i - 1], DYN_CURVE[i]
        if y <= b[1] then
            local t = (math.log(y) - math.log(a[1])) / (math.log(b[1]) - math.log(a[1]))
            return a[2] + (b[2] - a[2]) * t
        end
    end
    return last[2]
end

-- The look for `y` yards per unit: dot (true/false) and the size (0: not shown).
local function DynamicLook(y)
    local size = DynamicSize(y)
    return size < DYN_DOT_UNDER, size
end

-- Under the cursor, nodes are drawn larger, so the ones being pointed at are easier to make out.
-- Three rings, measured from the edge of the node at its largest: over the node itself, full size
-- (a hard zone); then out to the middle ring, easing down quickly; then out to the outer ring, a
-- gentle fade to nothing.
local HOVER_GROW = 0.4   -- the growth the gentle zone's (below) goes with; the real growth is by zoom
local HOVER_WIDE_GROW = 0.1 -- how much larger still at the middle ring
-- The hover by zoom, picked by eye in game: { yards per unit, growth over the node, ring 2,
-- ring 3 } (rings in UI units past the node's edge), blended between on a log scale.
local HOVER_CURVE = {
    { 1.34, 0.45, 56, 50 }, { 1.68, 0.45, 56, 50 }, { 2.10, 0.45, 28, 80 }, { 2.62, 0.55, 22, 110 },
    { 3.27, 0.55, 16, 50 }, { 4.09, 0.65, 38, 100 }, { 5.12, 1.00, 50, 135 }, { 6.40, 2.00, 46, 130 },
    { 8.00, 2.00, 20, 100 },
}
local function HoverAt(y)
    local c = HOVER_CURVE
    if y <= c[1][1] then return c[1][2], c[1][3], c[1][4] end
    if y >= c[#c][1] then return c[#c][2], c[#c][3], c[#c][4] end
    for i = 2, #c do
        local a, b = c[i - 1], c[i]
        if y <= b[1] then
            local t = (math.log(y) - math.log(a[1])) / (math.log(b[1]) - math.log(a[1]))
            return a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, a[4] + (b[4] - a[4]) * t
        end
    end
end
local function Ease(t) return t * t * (3 - 2 * t) end

local dynamic = CreateFrame("Frame")
local lastY, lastCount, lastCX, lastCY = nil, -1, nil, nil
dynamic:SetScript("OnUpdate", function()
    local map = WorldMapFrame
    -- The icons follow a zoom or resize first (dynamic mode measures them after).
    if PlaceWorldPins(false) then FN.dynamicDirty = true end
    if not (db and FN:WorldMode() == "dynamic" and db.worldmap and map and map:IsShown() and #mapPins > 0) then
        lastY, lastCount, lastCX = nil, -1, nil
        return
    end
    local y = YardsPerUnit(map) or DYN_CURVE[#DYN_CURVE][1]
    local fresh = FN.dynamicDirty or #mapPins ~= lastCount
    local zoomed = fresh or not lastY or math.abs(y - lastY) / lastY >= 0.005
    local ui = UIParent:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / ui, cy / ui
    if not (map.ScrollContainer or map):IsMouseOver() then cx, cy = nil, nil end
    local moved = cx ~= lastCX or cy ~= lastCY
    if not (zoomed or moved) then return end
    FN.dynamicDirty = nil
    lastY, lastCount, lastCX, lastCY = y, #mapPins, cx, cy
    local dot, size = DynamicLook(y)
    -- The hover for this zoom (its strength scales the gentle zone's too).
    local hoverGrow, hoverRing2, hoverRing3 = HoverAt(y)
    local growMul = hoverGrow / HOVER_GROW
    local ring2 = hoverRing2
    local ring3 = math.max(hoverRing3, ring2 + 1)
    local peakGrow = HOVER_GROW * growMul
    for i = 1, #mapPins do
        local pin = mapPins[i]
        if zoomed then
            pin.dynDot, pin.dynSize = dot, size
            -- The size wanted on screen, in the pin's own units (the map scales its pins itself too).
            pin.dynMul = ui / math.max(pin:GetEffectiveScale(), 0.01)
        end
        -- How much the hover circle grows this one.
        local boost = 1
        if cx then
            local px, py = pin:GetCenter()
            if px then
                local k = pin:GetEffectiveScale() / ui
                local d = math.sqrt((px * k - cx) ^ 2 + (py * k - cy) ^ 2)
                -- Measured from the node's edge at its largest, not its middle: anywhere over the
                -- grown node is the full growth (a hard zone, so it doesn't flicker while pointed
                -- at), easing off only once the cursor is past it.
                d = math.max(0, d - (pin.dynSize or 0) * (1 + peakGrow) / 2)
                if d < ring3 then
                    local grow
                    if d < ring2 then
                        -- Inside the middle ring: from full growth down to the gentle zone's.
                        grow = HOVER_WIDE_GROW + (HOVER_GROW - HOVER_WIDE_GROW) * Ease(1 - d / math.max(ring2, 1))
                    else
                        -- Between the middle and outer rings: the gentle zone, fading out.
                        grow = HOVER_WIDE_GROW * Ease(1 - (d - ring2) / (ring3 - ring2))
                    end
                    boost = 1 + grow * growMul
                    boost = math.floor(boost * 100 + 0.5) / 100 -- steps, so a tiny move redraws nothing
                end
            end
        end
        if zoomed or pin.dynBoost ~= boost then
            pin.dynBoost = boost
            StylePin(pin)
        end
    end
end)

-- Public -----------------------------------------------------------------------

-- Call after a change to which nodes are shown, or where.
function FN:Refresh()
    RebuildGrid()
    UpdateMinimap()
    QueueWorldMapRefresh()
end

-- Call after locations were added to a node (Record.lua).
function FN:PointsChanged(key)
    worldCache[key] = nil
    tipGrid = nil
    if FN.enabled[key] then FN:Refresh() end
    if FN.RefreshOptions then FN:RefreshOptions() end
end

-- Call after a change to looks only (sizes, colors, round icons): cheap enough for a slider drag.
-- Which saved pick the Mode setting shows and changes: the one for OpenMap while it is loaded.
function FN:WorldModeKey()
    return FN.openMapOn and "worldModeOpenMap" or "worldMode"
end

-- The world map look in use: dynamic with OpenMap (unless the player turned that off), otherwise
-- the pick saved for playing with or without OpenMap.
function FN:WorldMode()
    if FN.openMapOn and db.openMapDynamic then return "dynamic" end
    return db[FN:WorldModeKey()] or "normal"
end

function FN:Restyle()
    FN.dynamicDirty = true -- dynamic mode's sizes worked out again (its settings may have changed)
    for _, pin in pairs(active) do StylePin(pin) end
    for i = 1, #mapPins do StylePin(mapPins[i]) end
    if FN.MarkerPreview then FN:MarkerPreview() end -- the settings' sample
end

-- Startup ----------------------------------------------------------------------

local function InitDB()
    ForeverNodesDB = ForeverNodesDB or {}
    db = ForeverNodesDB
    -- A first install starts on the defaults: nothing older to carry over.
    if next(db) == nil then
        db.markerParts = true
        db.tips = {} -- each tooltip then takes its own defaults (see FN:TipCfg)
    end
    -- Once per account, new installs and players updating alike: the next world map opening
    -- points out the panel button and offers the tutorial.
    if not db.tutorialOffered then
        db.tutorialOffered = true
        db.spotlightDue = true
    end
    db.enabled = nil -- the old account-wide starting list: new characters now start empty

    -- Which nodes are ticked and whether the panel is open are kept per character;
    -- everything else stays account-wide. A new character starts with nothing ticked
    -- and the panel closed.
    ForeverNodesCharDB = ForeverNodesCharDB or {}
    local char = ForeverNodesCharDB
    local isNew = type(char.enabled) ~= "table"
    if isNew then char.enabled = {} end
    FN.enabled = char.enabled
    if type(char.panel) ~= "table" then
        -- A character from before this was per character carries on as the account was left.
        local old = not isNew and type(db.panel) == "table" and db.panel.open
        char.panel = { open = old and true or false }
    end

    -- Herbs and ore were recorded under one setting before; each now has its own.
    if type(db.recordGather) == "boolean" then
        if db.recordHerb == nil then db.recordHerb = db.recordGather end
        if db.recordOre == nil then db.recordOre = db.recordGather end
        db.recordGather = nil
    end
    -- The world map look was two tick boxes before (dot mode, dynamic mode); now one mode.
    if db.worldMode == nil and db.worldDots then db.worldMode = "dot" end
    db.worldModePicked = nil -- briefly used while testing: the mode followed OpenMap until picked
    db.worldDots, db.worldDynamic = nil, nil
    db.worldDynMin, db.worldDynMax, db.worldDynSwitch = nil, nil, nil -- dynamic mode's sizes are fixed now
    -- One-time (1.5.7): the default Circle became the circle alone, in each node type's own
    -- color. A nearby marker still exactly on the old default Circle (1.5.0 to 1.5.6) moves to
    -- the new one; one the player changed, or on Dot or a custom mix, stays as it is.
    if not db.circleDefault157 then
        local OLD_CIRCLE = {
            dotOn = false, dotColorMode = "prof", dotColor = { 1, 1, 1 }, dotSize = 4,
            dotEdgeOn = true, dotEdgeColorMode = "custom", dotEdgeColor = { 0, 0, 0, 0.63 },
            dotEdgeRadius = 2.5, dotEdgeWidth = 1,
            circleOn = true, circleColorMode = "prof", circleColor = { 0, 0, 0 }, circleRadius = 5,
            circleWidth = 1, circleEdgeOn = true, circleEdgeColorMode = "custom",
            circleEdgeColor = { 0, 0, 0, 0.63 }, circleEdgeRadius = 6, circleEdgeWidth = 1,
        }
        local function Same(a, b)
            if type(a) ~= type(b) then return false end
            if type(a) ~= "table" then
                return type(a) == "number" and math.abs(a - b) < 0.001 or a == b
            end
            for i = 1, 4 do
                local x, y = a[i], b[i]
                if (x == nil) ~= (y == nil) or (x and math.abs(x - y) >= 0.003) then return false end
            end
            return true
        end
        local untouched = db.markerParts
        for key, old in pairs(OLD_CIRCLE) do
            if not Same(db[key], old) then untouched = false end
        end
        if untouched then
            for key in pairs(OLD_CIRCLE) do
                local value = FN.defaults[key]
                db[key] = type(value) == "table" and { value[1], value[2], value[3], value[4] } or value
            end
        end
        db.circleDefault157 = true
    end
    for key, value in pairs(FN.defaults) do
        if key ~= "colors" and key ~= "icons" and type(db[key]) ~= type(value) then
            db[key] = type(value) == "table" and { value[1], value[2], value[3], value[4] } or value
        end
    end

    -- Picture settings per map. Settings saved before the split (one size / round /
    -- zoom for both maps) carry over to each map.
    if type(db.icons) ~= "table" then db.icons = {} end
    for where, look in pairs(FN.defaults.icons) do
        local saved = db.icons[where]
        if type(saved) ~= "table" then
            saved = {}
            db.icons[where] = saved
        end
        if type(saved.size) ~= "number" then saved.size = type(db.iconSize) == "number" and db.iconSize or look.size end
        if type(saved.round) ~= "boolean" then
            if type(db.round) == "boolean" then saved.round = db.round else saved.round = look.round end
        end
        if type(saved.zoom) ~= "number" then saved.zoom = type(db.zoom) == "number" and db.zoom or look.zoom end
    end
    db.iconSize, db.round, db.zoom, db.roundDefault = nil, nil, nil, nil
    -- One-time: docking to the world map became the default.
    if not db.dockDefault then
        db.dock = true
        db.dockDefault = true
    end
    -- One-time (1.2.2): the "circle or dot" choice became four parts that can show together.
    -- Each old look is rebuilt from its own settings (or the old defaults, where one was never
    -- saved), so markers look the same as before. The old settings are dropped afterwards.
    if not db.markerParts then
        local OLD = { nearStyle = "dot", circleSize = 9, circleLine = 2, circleBorder = 1,
            circleBorderColor = { 0, 0, 0 }, dotBorder = 0.5, dotBorderColor = { 0, 0, 0 },
            dotRing = false, dotRingSize = 13, dotRingWidth = 1, dotRingColor = { 0, 0, 0, 0.345 } }
        local function Old(key)
            local v = db[key]
            if type(v) ~= type(OLD[key]) then v = OLD[key] end
            return v
        end
        local function Copy(c) return { c[1], c[2], c[3], c[4] } end
        if Old("nearStyle") == "circle" then
            -- The old circle's size was across its outside edge.
            local size, line, border = Old("circleSize"), Old("circleLine"), Old("circleBorder")
            db.dotOn, db.dotEdgeOn = false, false
            db.circleOn, db.circleColorMode = true, "prof"
            db.circleWidth = line
            db.circleRadius = size / 2 - line / 2
            -- Its outline ran along both sides of the line, touching it: one wider ring under
            -- the circle, showing on each side of it, looks the same.
            db.circleEdgeOn = border > 0
            db.circleEdgeColorMode, db.circleEdgeColor = "custom", Copy(Old("circleBorderColor"))
            db.circleEdgeRadius = db.circleRadius
            db.circleEdgeWidth = line + 2 * border
        else
            local border = Old("dotBorder")
            db.dotOn, db.dotColorMode = true, "prof"
            -- The old border showed just outside the dot.
            db.dotEdgeOn = border > 0
            db.dotEdgeColorMode, db.dotEdgeColor = "custom", Copy(Old("dotBorderColor"))
            if border > 0 then db.dotEdgeWidth = border end
            db.dotEdgeRadius = db.dotSize / 2 + db.dotEdgeWidth / 2
            -- The old second ring becomes the circle, in its own color.
            local ringWidth = Old("dotRingWidth")
            db.circleOn = Old("dotRing")
            db.circleColorMode, db.circleColor = "custom", Copy(Old("dotRingColor"))
            db.circleWidth = ringWidth
            db.circleRadius = Old("dotRingSize") / 2 - ringWidth / 2
            db.circleEdgeOn = false
        end
        for key in pairs(OLD) do db[key] = nil end
        db.markerParts = true
    end
    -- Settings no longer used by this version.
    db.trainerCols, db.mapButtonSide, db.tipMinimap = nil, nil, nil
    if type(db.tips) == "table" then -- the 1.2.1 tooltip settings, once carried over (FN:TipCfg)
        db.tipWorldMap, db.tipOverworld, db.tipOverworldLine = nil, nil, nil
        db.tipBrackets, db.tipPosition, db.tipColor = nil, nil, nil
    end

    if type(db.colors) ~= "table" then db.colors = {} end
    for kind, color in pairs(FN.defaults.colors) do
        if type(db.colors[kind]) ~= "table" then
            db.colors[kind] = { color[1], color[2], color[3] }
        end
    end

    -- A node color picked the same as its node's default is forgotten, so it follows the default
    -- (which a later update may change).
    if type(db.nodeColors) ~= "table" then db.nodeColors = {} end
    for key, c in pairs(db.nodeColors) do
        local own = FN.NODE_COLORS[key]
        if type(c) ~= "table" or (own and math.abs((c[1] or 0) - own[1]) < 0.003
            and math.abs((c[2] or 0) - own[2]) < 0.003 and math.abs((c[3] or 0) - own[3]) < 0.003) then
            db.nodeColors[key] = nil
        end
    end

    -- One-time: replace the first release's guessed 100-yard default with the measured value.
    if not db.rangeMeasured then
        if db.range == 100 then db.range = FN.DEFAULT_RANGE end
        db.rangeMeasured = true
    end
    FN.db = db
end

local driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_LOGIN")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
driver:RegisterEvent("SKILL_LINES_CHANGED")
driver:RegisterEvent("MINIMAP_UPDATE_TRACKING")

local elapsedSince, sincePoleCheck = 0, 0
local function OnUpdate(_, elapsed)
    if next(active) then PlaceMinimapPins() end
    elapsedSince = elapsedSince + elapsed
    if elapsedSince < 0.2 then return end
    -- Re-check the main hand about once a second, in case an equipment event was missed.
    sincePoleCheck = sincePoleCheck + elapsedSince
    elapsedSince = 0
    if sincePoleCheck >= 1 then
        sincePoleCheck = 0
        local pole = CheckPole()
        if pole ~= poleEquipped then
            poleEquipped = pole
            if FN.UpdatePoleNote then FN:UpdatePoleNote() end
            QueueWorldMapRefresh()
            RebuildGrid()
        end
        -- Same for tracking, in case MINIMAP_UPDATE_TRACKING was missed.
        if UpdateTracking() and db.onlyTracked then
            QueueWorldMapRefresh()
            RebuildGrid()
        end
    end
    UpdateMinimap()
end

-- "/fn checkpole": what the addon sees in the main hand, for troubleshooting.
local function PrintPoleInfo()
    local id = GetInventoryItemID("player", INVSLOT_MAINHAND or 16)
    local classID, subClassID
    if id then classID, subClassID = select(6, C_Item.GetItemInfoInstant(id)) end
    local pools = 0
    for _, node in ipairs(FN.nodes) do
        if node.kind == "fish" and FN.enabled[node.key] then pools = pools + 1 end
    end
    print((FN.CHAT_TAG .. "main hand item %s, class %s, subclass %s, fishing pole: %s, pool types ticked: %d")
        :format(tostring(id), tostring(classID), tostring(subClassID), tostring(CheckPole()), pools))
end

-- The game's Gamepad UI (its controller mode), not just a controller plugged in: with the
-- regular UI a controller plays fine and the map works as with a mouse.
local function PadUIOn()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() and true or false
end
local padNoted = false -- the "/reload to match" note, said once

driver:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then return end
        InitDB()
        self:UnregisterEvent("ADDON_LOADED")
    elseif not db then
        return
    elseif event == "PLAYER_LOGIN" then
        -- Whether OpenMap is in use (every add-on has loaded by now, so it can be seen).
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
        FN.openMapOn = loaded and loaded("OpenMap") or false
        -- Whether the game's Gamepad UI is on, decided once per session: with it the panel sits
        -- beside the map and leaves the map's own workings alone (see SetQuestLog, Options.lua).
        FN.padUI = PadUIOn()
        pcall(self.RegisterEvent, self, "INPUT_DEVICE_INTERFACE_TRANSITION")
        poleEquipped = CheckPole()
        UpdateTracking()
        UpdateLearned()
        if FN.LoadRecorded then FN:LoadRecorded() end -- pools recorded in earlier sessions
        FN:TickNewNodes()
        RebuildGrid()
        self:SetScript("OnUpdate", OnUpdate)
        if WorldMapFrame then
            WorldMapFrame:HookScript("OnShow", QueueWorldMapRefresh)
            WorldMapFrame:HookScript("OnHide", QueueWorldMapRefresh)
            if WorldMapFrame.OnMapChanged then
                hooksecurefunc(WorldMapFrame, "OnMapChanged", OnWorldMapChanged)
            end
        end
        FN:SetupButtons()
        FN:PrintLogin()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_EQUIPMENT_CHANGED" then
        local pole = CheckPole()
        if pole ~= poleEquipped then
            poleEquipped = pole
            if FN.UpdatePoleNote then FN:UpdatePoleNote() end
            QueueWorldMapRefresh()
            RebuildGrid()
        end
        UpdateMinimap()
    elseif event == "SKILL_LINES_CHANGED" then
        if FN.RefreshOptions then FN:RefreshOptions() end
        local tracked = UpdateTracking() and db.onlyTracked -- a tracking spell learned
        local profession = UpdateLearned() and not db.showAll -- its resting ticks wake up
        if tracked or profession then FN:Refresh() end
    elseif event == "MINIMAP_UPDATE_TRACKING" then
        if UpdateTracking() and db.onlyTracked then FN:Refresh() end
    elseif event == "INPUT_DEVICE_INTERFACE_TRANSITION" then
        -- The Gamepad UI was switched on or off: the panel's docking follows after a reload.
        local now = PadUIOn()
        if now ~= FN.padUI and not padNoted then
            padNoted = true
            print(FN.CHAT_TAG .. "the Gamepad UI is now " .. (now and "on" or "off")
                .. ": /reload so the map panel docks to match.")
        end
    end
end)

-- The login line (also /fn version).
-- What's new in this version: a second line under the login one, very short and set in a few
-- spaces so it stands apart from the next addon's line. Shown at the first login
-- after it changes (a new version or new words), and with /fn version.
local WHATS_NEW = "Close Panel with Map option + Fake Node Fix"
local WHATS_NEW_LOOK = 5 -- (raise it when the line's look changes, so it shows again)

function FN:PrintLogin(always)
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "1.5.10"
    -- Logo, gold name, ring-gold version, grey "by", white author, a grey dash, gold /fn,
    -- and the button name fading letter by letter from the logo's lime to its cyan.
    -- The hint names the quickest way in that this player has on screen.
    local GREY = "|cffa0a0a0"
    local function Fade(word)
        local from, to, out, n = { 0x7f, 0xd6, 0x51 }, { 0x55, 0xe6, 0xe6 }, {}, #word
        for i = 1, n do
            local t = n > 1 and (i - 1) / (n - 1) or 0
            local function M(k) return math.floor(from[k] + (to[k] - from[k]) * t + 0.5) end
            out[i] = ("|cff%02x%02x%02x%s|r"):format(M(1), M(2), M(3), word:sub(i, i))
        end
        return table.concat(out)
    end
    local button = db.mapButtonShown and "map button"
        or (FN.MinimapButtonShown and FN:MinimapButtonShown() and "minimap button")
    local also = button and (GREY .. " or |r" .. Fade(button)) or ""
    print(FN.CHAT_ICON .. "|cffffd100Forever Nodes|r |cffc8a050v" .. version .. "|r"
        .. GREY .. " by |r|cffffffffLvcid|r" .. GREY .. " — |r"
        .. "|cffffd100/fn|r" .. also .. GREY .. " to open.|r")
    local seen = version .. " " .. WHATS_NEW_LOOK .. " " .. (WHATS_NEW or "")
    if WHATS_NEW and (always or db.whatsNewSeen ~= seen) then
        db.whatsNewSeen = seen
        -- Set in a few spaces: "New" in the version's ring gold between two dim gold dots, then
        -- the words in grey.
        local DOT = "|cff7a6332·|r"
        print("      " .. DOT .. " |cffc8a050New|r " .. DOT .. " " .. GREY .. WHATS_NEW .. "|r")
    end
end

-- Key Bindings (Bindings.xml): open or close Forever Nodes, as /fn does.
BINDING_HEADER_FOREVERNODES = "Forever Nodes"
BINDING_NAME_FOREVERNODES_TOGGLEPANEL = "Open or close the panel"
function ForeverNodes_TogglePanel()
    if FN.OpenFromCommand then FN:OpenFromCommand() end
end

SLASH_FOREVERNODES1 = "/fn"
SLASH_FOREVERNODES2 = "/fnodes"
SLASH_FOREVERNODES3 = "/forevernodes"
SlashCmdList.FOREVERNODES = function(text)
    text = text and text:lower() or ""
    local command = text:match("^%s*(%a+)")
    -- Prints the login line again (version, author, how to open).
    if command == "version" then FN:PrintLogin(true) return end
    if command == "help" or command == "tutorial" or command == "dfl" then
        db.spotlightDue = true
        -- dfl: the whole first launch again, the style picker after Okay included.
        if command == "dfl" then db.styleOffered = nil end
        print(FN.CHAT_TAG .. "the quick guide shows the next time the world map opens")
        return
    end
    if command == "style" then
        FN:ShowStylePicker()
        return
    end
    if text:match("^%s*checkpole") then
        PrintPoleInfo()
    elseif text:match("^%s*ttdebug") then
        -- Prints what the minimap tooltip matching sees (widths, candidates, learned padding).
        FN.tipDebug = not FN.tipDebug
        print(FN.CHAT_TAG .. "minimap tooltip debug " .. (FN.tipDebug and "on" or "off"))
    elseif text:match("^%s*ttreset") then
        db.tipWidthPads = nil
        print(FN.CHAT_TAG .. "minimap tooltip widths forgotten; they are learned again")
    elseif text:match("^%s*debug") then
        -- Prints where fishing loot came from, to check that pool recording sees pools.
        db.debug = not db.debug
        print(FN.CHAT_TAG .. "debug messages " .. (db.debug and "on" or "off"))
    else
        FN:OpenFromCommand()
    end
end
