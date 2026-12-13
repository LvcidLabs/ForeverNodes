-- Run from the addon directory with Lua 5.1: lua Tools/test_minimap.lua
-- Exercise the real minimap update and settings paths with a single stationary vein.
local x, y = 100, 0
local HBD = {}
function HBD:GetWorldCoordinatesFromZone() return 0, 0, 1 end
function HBD:GetPlayerWorldPosition() return x, y, 1 end
function LibStub() return HBD end
function IsInInstance() return false end
function GetCVar() return "0" end
function GetMinimapShape() return "SQUARE" end
function GetInventoryItemID() end
function InCombatLockdown() return false end
function GetTime() return 10 end
function wipe(t) for k in pairs(t) do t[k] = nil end end
C_Minimap = { GetViewRadius = function() return 240 end }
C_Timer = { After = function(_, fn) fn() end }
SlashCmdList = {}

local frames, driver = {}
local frame = {}
frame.__index = frame
function frame:Show() self.shown = true end
function frame:Hide() self.shown = false end
function frame:IsShown() return self.shown end
function frame:SetTexture(t) self.texture = t end
function frame:SetSize(w, h) self.width, self.height = w, h end
function frame:GetWidth() return self.width end
function frame:GetHeight() return self.height end
function frame:GetSize() return self.width, self.height end
function frame:GetParent() return self.parent end
function frame:SetParent(p) self.parent = p end
function frame:GetFrameLevel() return 1 end
function frame:CreateTexture() return setmetatable({}, frame) end
frame.CreateMaskTexture = frame.CreateTexture
function frame:SetScript(name, fn) self[name] = fn end
function frame:RegisterEvent(event)
    if event == "PLAYER_LOGIN" then driver = self end
end
for _, name in ipairs({ "ClearAllPoints", "SetPoint", "SetAllPoints", "EnableMouse", "SetScale",
    "UnregisterEvent", "SetFrameLevel", "SetTexCoord", "SetVertexColor",
    "AddMaskTexture", "RemoveMaskTexture" }) do
    frame[name] = function() end
end
function CreateFrame(_, name, parent)
    local f = setmetatable({ parent = parent }, frame)
    if name then _G[name] = f end
    frames[#frames + 1] = f
    return f
end
UIParent = CreateFrame()
Minimap = CreateFrame()
Minimap:SetSize(200, 200)

local FN = {
    nodes = {
        { key = "copper_vein", kind = "ore", icon = "Ore\\copper", skill = 1 },
        { key = "peacebloom", kind = "herb", icon = "Herb\\peacebloom", skill = 1 },
    },
    points = { copper_vein = { [1438] = { 0.5, 0.5 } } },
    SetupButtons = function() end,
    TipCfg = function() return { on = false } end,
}
assert(loadfile("Core.lua"))("ForeverNodes", FN)
FN.PrintLogin = function() end
ForeverNodesCharDB = { enabled = { copper_vein = true } }
driver:OnEvent("ADDON_LOADED", "ForeverNodes")
local db = FN.db
db.onlyTracked, db.circleOn = false, false
driver:OnEvent("PLAYER_LOGIN")
-- OpenMap - MiniMap scans direct children before the first pins are placed.
local layer
for _, f in ipairs(frames) do if f.parent == Minimap then layer = f end end
assert(layer, "expected a permanent minimap layer at login")
driver:OnEvent("PLAYER_ENTERING_WORLD")
driver:OnUpdate(0)

local pin
for _, f in ipairs(frames) do if f.where == "minimap" then pin = f end end
assert(pin and pin.parent == layer)
local function expect(part)
    assert(pin.shown, "expected a visible minimap pin")
    for _, key in ipairs({ "icon", "halo", "inner", "mark", "edge" }) do
        assert(pin[key].shown == (key == part), "expected " .. part .. ", check " .. key)
    end
    if part == "icon" then
        assert(pin.icon.texture == FN.nodes[1].icon and pin.width == db.icons.minimap.size)
    end
end
local function move(dx, dy)
    x, y = dx, dy or 0
    driver:OnUpdate(0.2)
end

expect("icon") -- no marker parts enabled on login
local sample = FN:NewMarkerSample(UIParent, FN.nodes[1])
FN:DrawMarkerSample(sample)
assert(sample.icon.shown and not sample.goldDot.shown)
FN:DrawMarkerSample(sample, FN.defaults) -- /fn style's Circle preset
assert(not sample.icon.shown and sample.goldDot.shown and sample.halo.shown)
FN:DrawMarkerSample(sample)
assert(sample.icon.shown and not sample.goldDot.shown and not sample.halo.shown)

for key, part in pairs({ circleOn = "halo", circleEdgeOn = "inner", dotOn = "mark", dotEdgeOn = "edge" }) do
    db[key] = true
    FN:Restyle()
    expect(part)
    db[key] = false
    FN:Restyle()
    expect("icon") -- switching the last part off without moving
end
db.dotOn, db.dotSize = true, 0
FN:Restyle()
expect("icon")
db.circleOn = true
FN:Restyle()
expect("halo")
move(192)
expect("halo") -- 3 yards of hysteresis
move(193)
expect("icon")
move(190)
expect("icon")
move(189)
expect("halo")
move(200, 150)
expect("icon") -- inside a square but outside a round minimap
db.minimapShape = "round"
move(200, 150)
assert(not pin.shown)
move(229)
assert(not pin.shown) -- beyond 95% of the view radius
move(100)
expect("halo")
db.minimap = false
FN:Refresh()
assert(not pin.shown)

-- The same frame can show a world map picture and then return to the minimap.
WorldMapFrame = CreateFrame()
function WorldMapFrame:GetMapID() return 1438 end
function WorldMapFrame:GetCanvas() return self end
WorldMapFrame:Show()
FN:Refresh()
assert(FN.mapPins[1] == pin and pin.parent ~= layer and pin.icon.shown and not pin.halo.shown)
WorldMapFrame:Hide()
FN:Refresh()
db.minimap, db.range = true, 0
FN:Refresh()
driver:OnUpdate(0)
assert(pin.parent == layer)
expect("icon") -- the recycled pin no longer needs a marker
print("Minimap checks passed")

-- /fn style stays alive between openings, even when the settings panel was never built.
for _, name in ipairs({ "SetFrameStrata", "SetToplevel", "SetClampedToScreen", "SetMovable",
    "RegisterForDrag", "SetText", "SetColorTexture", "SetWidth", "SetHeight", "SetJustifyH",
    "SetDrawLayer", "SetTextColor", "SetNormalFontObject", "SetHighlightFontObject", "HookScript", "Raise" }) do
    frame[name] = function() end
end
frame.GetFontString, frame.CreateFontString = frame.CreateTexture, frame.CreateTexture
UISpecialFrames, tinsert = {}, table.insert
assert(loadfile("Options.lua"))("ForeverNodes", FN)
local profession
function FN:GetSkillInfo(kind)
    if kind == profession then return { rank = 1, effective = 1 } end
end
db.circleOn, db.dotOn = false, false
FN:ShowStylePicker()
local picker = ForeverNodesStylePicker
local custom = picker.choices[3].sample
assert(custom.icon.texture == FN.byKey.peacebloom.icon)
picker:Hide()
profession = "ore"
driver:OnEvent("SKILL_LINES_CHANGED")
FN:ShowStylePicker()
assert(custom.icon.texture == FN.byKey.copper_vein.icon, "reopen after learning Mining")
for _, choice in ipairs(picker.choices) do assert(choice.sample.node == FN.byKey.copper_vein) end
profession = nil
driver:OnEvent("SKILL_LINES_CHANGED")
assert(custom.icon.texture == FN.byKey.peacebloom.icon, "unlearn Mining with picker open")
for _, choice in ipairs(picker.choices) do assert(choice.sample.node == FN.byKey.peacebloom) end
print("Style picker profession checks passed")
