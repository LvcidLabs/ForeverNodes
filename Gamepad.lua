local _, FN = ...

-- The panel with a controller, with the game's Gamepad UI on (FN.padUI) ------------------------
-- The game's controller cursor works only for the game's own windows, and an addon can't join
-- it without the game blaming the addon for what the cursor does next (see SetQuestLog,
-- Options.lua). So the panel has a cursor of its own, a gold outline around what it is on:
--   * D-pad right from the quest log moves it into the panel, back on what it was on last
--     (this session), else at the row nearest the game's cursor. With the panel closed it goes to
--     the map's button instead (A opens the panel and the cursor goes on into it). Only from the
--     quest log: on the map itself D-pad right is the map's. The quest log dims and the game's cursor and its tooltip are put away meanwhile,
--     and "A Select  B Back" shows under the panel.
--   * There the D-pad moves it (see FN:PadNavRows for the rows; each row goes left to right as
--     it is on screen; held down, it keeps moving) and A presses what it is on. X sorts, Y opens
--     or closes the trainers, LB/RB change tabs (their pictures show on what they work).
--   * On the Settings page the cursor visits every control it shows (SettingsRows): A ticks boxes,
--     presses buttons, opens and closes sections and picks a switch's part; on a list of choices
--     A steps to the next one; a slider or number box is taken with A and changed with left and
--     right (Grab).
--   * D-pad left from the start of a row hands it back to the game's cursor, where it was. B is
--     the game's as ever (it closes the map).
-- While the panel has it, the D-pad, A, X, Y and the bumpers are ours: priority overrides, the way the game binds
-- its own controller buttons, on buttons of our own. The game's cursor is only read (where it
-- is). It lets go when the panel or the map closes, the controller goes to the map itself, the
-- player steps out of the interface, or a fight starts (bindings can't change during one).

local map -- the world map, from FN:SetupGamepad (at login)

local inPanel = false     -- the panel has the cursor
local current             -- what the cursor is on
local last                -- what it was on when it last handed back (this session: until a reload)
local enterBound = false  -- D-pad right is ours (to come in)
local navBound = false    -- the D-pad and A are ours (in the panel)
local DIM = 0.45          -- the quest log while the panel has the cursor
local StopRepeat          -- (below: ends a held D-pad's moving)
local grabbed             -- the slider or number box the D-pad's left and right are changing
local Grabbable, Grab, Adjust, Release -- (below)
local GOLD = { 1, 0.82, 0 }

-- The controller's picture for a button, as the game's own prompts draw it (for the kind of
-- controller in use), or nil. A read of the game's table: nothing of the game's is changed.
function FN:PadAtlas(key)
    local util = InputIconTextureSetUtility
    if not (util and util.GetNormalActiveInputIconButtonTexture) then return nil end
    local ok, atlas = pcall(util.GetNormalActiveInputIconButtonTexture, key)
    return ok and type(atlas) == "string" and atlas or nil
end

local function Click(name, onClick)
    local b = CreateFrame("Button", name, UIParent)
    b:SetScript("OnClick", onClick)
    return b
end

-- The cursor: a gold outline around what it is on, gently breathing.
local outline = CreateFrame("Frame", nil, UIParent)
outline:SetFrameStrata("TOOLTIP")
outline:Hide()
do
    local glow = outline:CreateTexture(nil, "BACKGROUND")
    glow:SetAllPoints()
    glow:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.10)
    outline.edges = {}
    local function Edge(a, b, horizontal)
        local t = outline:CreateTexture(nil, "BORDER")
        t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.95)
        outline.edges[#outline.edges + 1] = t
        t:SetPoint(a)
        t:SetPoint(b)
        if horizontal then t:SetHeight(2) else t:SetWidth(2) end
    end
    Edge("TOPLEFT", "TOPRIGHT", true)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", true)
    Edge("TOPLEFT", "BOTTOMLEFT", false)
    Edge("TOPRIGHT", "BOTTOMRIGHT", false)
    local breathe = outline:CreateAnimationGroup()
    breathe:SetLooping("BOUNCE")
    local fade = breathe:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.55)
    fade:SetDuration(0.8)
    fade:SetSmoothing("IN_OUT")
    breathe:Play()
end
-- White while a slider or number has the D-pad's left and right (see Grab below), gold otherwise.
local function TintOutline(white)
    local r, g, b = GOLD[1], GOLD[2], GOLD[3]
    if white then r, g, b = 1, 1, 1 end
    for _, t in ipairs(outline.edges) do t:SetColorTexture(r, g, b, 0.95) end
end
local function PlaceOutline(target)
    outline:ClearAllPoints()
    outline:SetPoint("TOPLEFT", target, "TOPLEFT", -3, 3)
    outline:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 3, -3)
    outline:Show()
end

-- "A Select  B Back" under the panel while it has the cursor, in a box like the game's own prompts
-- (a dark fill with a thin light edge).
local FOOTER_PAD = 10
local footer = CreateFrame("Frame", nil, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
footer:SetSize(10, 40)
footer:SetFrameStrata("TOOLTIP")
if footer.SetBackdrop then
    footer:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    footer:SetBackdropColor(0.04, 0.04, 0.04, 0.85)
    footer:SetBackdropBorderColor(0.62, 0.56, 0.44, 1)
end
footer:Hide()
local function Prompt(key, short, text, after)
    local icon = footer:CreateTexture(nil, "OVERLAY")
    icon:SetSize(32, 32)
    if after then icon:SetPoint("LEFT", after, "RIGHT", 14, 0) else icon:SetPoint("LEFT", FOOTER_PAD, 0) end
    local keyText = footer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    keyText:SetPoint("CENTER", icon)
    local label = footer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    label:SetText(text)
    label:SetShadowOffset(1, -1)
    return { icon = icon, keyText = keyText, label = label, key = key, short = short }
end
local selectPrompt = Prompt("PAD1", "A", "Select")
local backPrompt = Prompt("PAD2", "B", "Back", selectPrompt.label)
-- While a slider or number is being changed: "A Done  < > Adjust".
local leftPrompt = Prompt("PADDLEFT", "<", "", selectPrompt.label)
local rightPrompt = Prompt("PADDRIGHT", ">", "Adjust", leftPrompt.icon)
rightPrompt.icon:ClearAllPoints()
rightPrompt.icon:SetPoint("LEFT", leftPrompt.icon, "RIGHT", 0, 0)
local function ShowFooter(on, adjusting)
    if not on then
        footer:Hide()
        return
    end
    selectPrompt.label:SetText(adjusting and "Done" or "Select")
    local shown = adjusting and { selectPrompt, leftPrompt, rightPrompt } or { selectPrompt, backPrompt }
    for _, p in ipairs({ backPrompt, leftPrompt, rightPrompt }) do
        p.icon:Hide()
        p.keyText:Hide()
        p.label:Hide()
    end
    local width = FOOTER_PAD * 2 - 14
    for _, p in ipairs(shown) do
        p.keyText:Show()
        p.label:Show()
        local atlas = FN:PadAtlas(p.key)
        if atlas then p.icon:SetAtlas(atlas) end
        p.icon:SetShown(atlas ~= nil)
        p.keyText:SetText(atlas and "" or p.short) -- (no picture: the button's name)
        if p == leftPrompt then
            width = width + 32 -- (its picture only: the right one follows straight on)
        else
            width = width + 32 + 6 + p.label:GetStringWidth() + 14
        end
    end
    footer:SetWidth(width)
    footer:ClearAllPoints()
    local panel = _G.ForeverNodesOptions
    if panel then
        footer:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", 0, -6)
    else
        footer:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -40, 40)
    end
    footer:Show()
end

-- Is `frame` the quest log or inside it?
local function InQuestLog(frame)
    local log = map and map.QuestLog
    for _ = 1, 25 do
        if not frame or (frame.IsForbidden and frame:IsForbidden()) then return false end
        if frame == log then return true end
        frame = frame.GetParent and frame:GetParent()
    end
    return false
end

-- The game's cursor: where it is (a read). Put away while the panel has it: its pointer hidden,
-- the quest log and the map's button prompts dimmed (its tooltip: QuestTooltip).
local GAME_FOOTERS = { "questLogFooter", "questDetailsFooter", "worldMapFooter" }
local function GameCursorButton()
    return SmartNavigation and SmartNavigation.currentButton
end
-- The map's button prompts: each is drawn by its footer's legend frame (made when first shown,
-- and made again as the game changes them), so this is done again while the panel has the cursor.
local function DimGameFooters(on)
    for _, key in ipairs(GAME_FOOTERS) do
        local prompts = map[key]
        local legend = prompts and prompts.inputLegend
        if legend and legend.SetAlpha then legend:SetAlpha(on and DIM or 1) end
    end
end
local function ShowGameCursor(on)
    local pointer = SmartNavigation and SmartNavigation.Pointer
    if pointer and pointer.SetAlpha then pointer:SetAlpha(on and 1 or 0) end
    if map.QuestLog then map.QuestLog:SetAlpha(on and 1 or DIM) end
    DimGameFooters(not on)
end

local function Hover(target, on)
    local script = target and target:GetScript(on and "OnEnter" or "OnLeave")
    if script then pcall(script, target) end
end

-- Is `target` in the scrolling list (somewhere under its scroll child)?
local function InList(target, scroll)
    local child = scroll and scroll.child
    local frame = target
    for _ = 1, 10 do
        frame = frame and frame:GetParent()
        if not frame then return false end
        if frame == child then return true end
    end
    return false
end

local function ScrollTo(scroll, to)
    local range = scroll.range or (scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange()) or to
    scroll:SetVerticalScroll(math.max(0, math.min(range, to)))
    if scroll.Update then scroll:Update() end
end

-- Scrolls the list so `target` is in view, when it is in the list. Near the list's start (the
-- trainer list's heading, the first rows) it goes right back to the top, so nothing above stays
-- hidden.
local function ShowInList(target, scroll)
    if not InList(target, scroll) then return end
    local top, bottom = target:GetTop(), target:GetBottom()
    local sTop, sBottom, cTop = scroll:GetTop(), scroll:GetBottom(), scroll.child:GetTop()
    if not (top and bottom and sTop and sBottom and cTop) then return end
    local viewTop = sTop - (scroll.fadeTop or 0)
    if target.padTop then
        -- A Settings section's header: where it is in the list, held at the top of the view or not.
        local natural = target.padTop()
        if natural then bottom, top = natural - (top - bottom), natural end
    elseif scroll.padSettings and FN.PadSettingsCover then
        -- Below the open section's header while it is held at the top: what is under it is hidden.
        local cover = FN:PadSettingsCover()
        if cover and cover < viewTop then viewTop = cover end
    end
    local now, to = scroll:GetVerticalScroll(), nil
    if cTop - top < 70 then
        to = 0
    elseif bottom < sBottom then
        to = now + (sBottom - bottom) + 4
    elseif top > viewTop then
        to = now - (top - viewTop) - 4
    end
    if to and to ~= now then ScrollTo(scroll, to) end
end

-- Is `target` wholly in the list's view?
local function InView(target, scroll)
    local top, bottom = target:GetTop(), target:GetBottom()
    local sTop, sBottom = scroll:GetTop(), scroll:GetBottom()
    return top and bottom and sTop and sBottom and bottom >= sBottom - 2 and top <= sTop + 2 or false
end

local function SetCurrent(target, scroll)
    if current ~= target then
        Hover(current, false)
        current = target
        Hover(current, true)
    end
    if not current then
        outline:Hide()
        return
    end
    ShowInList(current, scroll)
    PlaceOutline(current)
end

-- The panel's rows (FN:PadNavRows), each in the order it is on screen, left to right.
local function ByLeft(a, b) return (a:GetLeft() or 0) < (b:GetLeft() or 0) end
-- With the panel closed, the map's button is the one stop (A opens the panel, and the cursor
-- goes on into it).
-- The Settings page's controls, found on the page itself (whatever its open section shows), in
-- rows as they are on screen: each column top to bottom (side by side in the floating window,
-- one under the other in the docked panel), what sits level in a row together. A slider's row
-- is its whole line (label, bar, value).
local PAD_KINDS = { Button = true, CheckButton = true, Slider = true, EditBox = true }
local function Usable(f)
    if f.padParts then return false end -- (a switch of several parts: each part is its own stop)
    if f.IsEnabled and not f:IsEnabled() then return false end
    return f:IsMouseEnabled() or f.padPart or false
end
local function FindControls(root, out)
    for _, f in ipairs({ root:GetChildren() }) do
        if f:IsVisible() then
            local kind = f:GetObjectType()
            if PAD_KINDS[kind] and Usable(f) then
                local holder = kind == "Slider" and f:GetParent()
                out[#out + 1] = (holder and holder.slider == f) and holder or f
            end
            if kind ~= "Slider" then FindControls(f, out) end
        end
    end
end
local function ColumnOf(f, child)
    for _ = 1, 12 do
        local parent = f:GetParent()
        if not parent or parent == child then return f end
        f = parent
    end
    return f
end
local function MidOf(f)
    local top = (f.padTop and f.padTop()) or f:GetTop()
    return top and top - f:GetHeight() / 2 or 0
end
local ROW_SLACK = 8 -- (centres this close count as one row)
local function SettingsRows(scroll, rows)
    local found = {}
    FindControls(scroll.child, found)
    local columns, columnOf = {}, {}
    for _, f in ipairs(found) do
        local col = ColumnOf(f, scroll.child)
        if not columnOf[col] then
            columnOf[col] = {}
            columns[#columns + 1] = col
        end
        local list = columnOf[col]
        list[#list + 1] = f
    end
    -- (left to right; one under the other: top to bottom)
    table.sort(columns, function(a, b)
        local al, bl = a:GetLeft() or 0, b:GetLeft() or 0
        if math.abs(al - bl) > 20 then return al < bl end
        return (a:GetTop() or 0) > (b:GetTop() or 0)
    end)
    for _, col in ipairs(columns) do
        local list = columnOf[col]
        table.sort(list, function(a, b) return MidOf(a) > MidOf(b) end)
        local row, rowMid
        for _, f in ipairs(list) do
            local mid = MidOf(f)
            if row and math.abs(mid - rowMid) <= ROW_SLACK then
                row[#row + 1] = f
            else
                row, rowMid = { f }, mid
                rows[#rows + 1] = row
            end
        end
    end
end
local function Rows()
    if not (FN.PadNavRows and FN.MapPanelOpen and FN:MapPanelOpen()) then
        local btn = _G.ForeverNodesWorldMapButton
        if btn and btn:IsVisible() then return { { btn } } end
        return {}
    end
    local rows, scroll = FN:PadNavRows()
    if scroll and scroll.padSettings and scroll.child then SettingsRows(scroll, rows) end
    for _, list in ipairs(rows) do
        if #list > 1 then table.sort(list, ByLeft) end
    end
    return rows, scroll
end

local function Locate(rows, target)
    for r, list in ipairs(rows) do
        for c, b in ipairs(list) do
            if b == target then return r, c end
        end
    end
end

-- The one in `list` across from `x`; the start of the row nearest the height `y`.
local function NearestTo(list, x)
    local best, bestD
    for _, b in ipairs(list) do
        local bx = b:GetCenter()
        local d = (bx and x) and math.abs(bx - x) or 0
        if not bestD or d < bestD then best, bestD = b, d end
    end
    return best
end
local function RowNearest(rows, y)
    local best, bestD
    for _, list in ipairs(rows) do
        local b = list[1]
        local _, by = b:GetCenter()
        local d = (by and y) and math.abs(by - y) or 0
        if not bestD or d < bestD then best, bestD = b, d end
    end
    return best
end

-- The right stick, while the panel has the cursor: it scrolls the panel's list (as the game's quest
-- log scrolls with it), faster the further it is pushed. A frame of ours on top listens to the
-- stick and says it took it, so the quest log (the game's own listener) stays still meanwhile;
-- the rest of the time the stick is the quest log's as ever. When the cursor's row scrolls out of
-- sight the cursor moves to the nearest row still in view.
local STICK_DEAD, STICK_SPEED = 0.2, 1100 -- (dead zone; pixels a second, pushed all the way)
local stickY = 0
local stick = CreateFrame("Frame", nil, UIParent)
stick:SetFrameStrata("TOOLTIP")
stick:Hide()
stick:SetScript("OnGamePadStick", function(_, which, _, y)
    if which ~= "Camera" then return true end -- (the left stick goes on as ever)
    stickY = y or 0
    return false
end)
local function NearestInView(rows, scroll)
    local _, cy = current:GetCenter()
    local best, bestD
    for _, list in ipairs(rows) do
        local b = list[1]
        if InList(b, scroll) and InView(b, scroll) then
            local _, by = b:GetCenter()
            local d = (by and cy) and math.abs(by - cy) or 0
            if not bestD or d < bestD then best, bestD = b, d end
        end
    end
    return best
end
stick:SetScript("OnUpdate", function(_, elapsed)
    if not inPanel or math.abs(stickY) < STICK_DEAD then return end
    local rows, scroll = Rows()
    if not (scroll and scroll.child) then return end
    ScrollTo(scroll, scroll:GetVerticalScroll() - stickY * STICK_SPEED * elapsed)
    if current and InList(current, scroll) and not InView(current, scroll) then
        local near = NearestInView(rows, scroll)
        if near then SetCurrent(near) end
    end
end)
local function ClaimStick(on)
    stickY = 0
    if stick.EnableGamePadStick then stick:EnableGamePadStick(on) end
    stick:SetShown(on)
end

-- The game's right-stick hint ("R" with up and down) on the list's scroll bar while the panel has
-- the cursor, as the quest log has it on its own: our own copy of the picture.
local hint = CreateFrame("Frame", nil, UIParent)
hint:SetSize(32, 32)
hint:SetFrameStrata("TOOLTIP")
hint:Hide()
local hintArt = hint:CreateTexture(nil, "ARTWORK")
hintArt:SetPoint("TOPLEFT", -8, 8)
hintArt:SetPoint("BOTTOMRIGHT", 8, -8)
local function StickAtlas()
    local atlas = FN:PadAtlas(GAMEPAD_STICK_RIGHT_VERTICAL)
    if atlas then
        local flat = atlas:gsub("%-normal$", "-flat-normal") -- (the flat one, as the game's hint uses)
        if flat ~= atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(flat) then return flat end
        return atlas
    end
    return "gamepad-xbox1-stick-updown-flat-normal"
end
local function ShowHint(scroll)
    local bar = scroll and scroll.stockBar
    local thumb = bar and bar:IsShown() and bar.Track and bar.Track.Thumb or nil
    if not thumb and scroll and scroll.grip and scroll.grip:IsShown() then thumb = scroll.grip end
    if not (inPanel and thumb) then
        hint:Hide()
        return
    end
    if not hint:IsShown() then hintArt:SetAtlas(StickAtlas()) end
    hint:ClearAllPoints()
    hint:SetPoint("CENTER", thumb, "CENTER")
    hint:Show()
end

local function Bind(on)
    local owner = ForeverNodesPadUp
    if on then
        SetOverrideBindingClick(owner, true, "PADDUP", "ForeverNodesPadUp", "LeftButton")
        SetOverrideBindingClick(owner, true, "PADDDOWN", "ForeverNodesPadDown", "LeftButton")
        SetOverrideBindingClick(owner, true, "PADDLEFT", "ForeverNodesPadLeft", "LeftButton")
        SetOverrideBindingClick(owner, true, "PADDRIGHT", "ForeverNodesPadRight", "LeftButton")
        SetOverrideBindingClick(owner, true, "PAD1", "ForeverNodesPadPress", "LeftButton")
        SetOverrideBindingClick(owner, true, "PAD3", "ForeverNodesPadSort", "LeftButton")
        SetOverrideBindingClick(owner, true, "PAD4", "ForeverNodesPadTrainers", "LeftButton")
        SetOverrideBindingClick(owner, true, "PADLSHOULDER", "ForeverNodesPadPrevTab", "LeftButton")
        SetOverrideBindingClick(owner, true, "PADRSHOULDER", "ForeverNodesPadNextTab", "LeftButton")
    else
        ClearOverrideBindings(owner)
    end
    navBound = on
end

-- X, Y and the bumpers while the panel has the cursor (in place of the quest log's map, menu and
-- top bar lists): X sorts (the trainer list's Dist/Price while the cursor is in that list, else
-- Lvl/A-Z), Y opens or closes the trainers (the skill bar's click), LB and RB open the tab on the
-- left or right (around from the row's ends) and put the cursor on it. Each shows the
-- controller's picture on what it works, while the panel has the cursor.
local badges = CreateFrame("Frame", nil, UIParent)
badges:SetFrameStrata("TOOLTIP")
badges:SetAllPoints()
badges:Hide()
local BADGE = 22
local function Badge(key, short)
    local art = badges:CreateTexture(nil, "OVERLAY")
    art:SetSize(BADGE, BADGE)
    local text = badges:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("CENTER", art)
    return { art = art, text = text, key = key, short = short }
end
local sortBadge, trainBadge = Badge("PAD3", "X"), Badge("PAD4", "Y")
local prevBadge, nextBadge = Badge("PADLSHOULDER", "LB"), Badge("PADRSHOULDER", "RB")
-- Puts `badge` at `point` of `target` (relPoint, x, y), or away when there's no `target` to show
-- it on (gone, or scrolled out of the list's view).
local function PlaceBadge(badge, target, scroll, point, relPoint, x, y)
    badge.art:ClearAllPoints()
    if not (target and target:IsVisible()) or (InList(target, scroll) and not InView(target, scroll)) then
        badge.art:Hide()
        badge.text:Hide()
        return
    end
    badge.art:SetPoint(point, target, relPoint, x, y)
    local atlas = FN:PadAtlas(badge.key)
    if atlas and atlas ~= badge.atlas then badge.art:SetAtlas(atlas) end
    badge.atlas = atlas
    badge.art:SetShown(atlas ~= nil)
    badge.text:SetText(atlas and "" or badge.short) -- (no picture: the button's name)
    badge.text:Show()
end
local function ShowBadges(on)
    if not on then
        badges:Hide()
        return
    end
    local _, scroll = Rows()
    local sort, bar = FN:PadControls(current)
    -- X on the middle of the toggle's bottom edge; Y at the skill bar's right end; LB and
    -- RB just outside the tab row's ends.
    PlaceBadge(sortBadge, sort, scroll, "CENTER", "BOTTOM", 0, 0)
    PlaceBadge(trainBadge, bar, scroll, "RIGHT", "RIGHT", -4, 0)
    local tabs = FN:PadTabs()
    PlaceBadge(prevBadge, tabs[1], scroll, "CENTER", "LEFT", -13, 0)
    PlaceBadge(nextBadge, tabs[#tabs], scroll, "CENTER", "RIGHT", 16, 0)
    badges:Show()
end

Click("ForeverNodesPadSort", function()
    if not inPanel then return end
    local sort = FN:PadControls(current)
    if sort and sort:IsVisible() then sort:Click("LeftButton") end
    ShowBadges(true)
end):RegisterForClicks("AnyDown")
Click("ForeverNodesPadTrainers", function()
    if not inPanel then return end
    local _, bar = FN:PadControls(current)
    if not (bar and bar:IsVisible()) then return end
    bar:Click("LeftButton")
    local rows, scroll = Rows()
    if not Locate(rows, current) then SetCurrent(bar, scroll) end -- (it was in the trainer list)
    ShowBadges(true)
end):RegisterForClicks("AnyDown")
local function NextTab(step)
    if not inPanel then return end
    local tabs, open = FN:PadTabs()
    if #tabs == 0 then return end
    local tab = tabs[((open or 1) - 1 + step) % #tabs + 1]
    tab:Click("LeftButton")
    local _, scroll = Rows()
    SetCurrent(tab, scroll)
    ShowBadges(true)
end
Click("ForeverNodesPadPrevTab", function() NextTab(-1) end):RegisterForClicks("AnyDown")
Click("ForeverNodesPadNextTab", function() NextTab(1) end):RegisterForClicks("AnyDown")

-- A slider or a number box (the Settings page): A takes it, then the D-pad's left and right change
-- it (held down, it keeps changing), and A again, or up or down, is done with it. The outline
-- turns white meanwhile, and "A Done  < > Adjust" shows under the panel.
function Grabbable(t)
    if not t then return false end
    if t.slider and t.slider.GetValue then return true end
    return t.GetObjectType and t:GetObjectType() == "EditBox" and t:IsNumeric() or false
end
function Grab(t)
    grabbed = t
    TintOutline(true)
    ShowFooter(true, true)
end
function Adjust(dir)
    local t = grabbed
    if not t then return end
    if t.slider then
        local s = t.slider
        local lo, hi = s:GetMinMaxValues()
        local step = s:GetValueStep()
        if not step or step <= 0 then step = (hi - lo) / 20 end
        s:SetValue(math.max(lo, math.min(hi, s:GetValue() + dir * step)))
    else
        local n = (tonumber(t:GetText()) or 0) + dir * 5
        t:SetText(tostring(math.max(0, math.min(999, n))))
    end
end
function Release()
    local t = grabbed
    if not t then return end
    grabbed = nil
    TintOutline(false)
    if t.slider then
        -- (a slider that saves when the mouse lets go: saved now)
        local up = t.slider:GetScript("OnMouseUp")
        if up then pcall(up, t.slider) end
    else
        local apply = t:GetScript("OnEnterPressed")
        if apply then pcall(apply, t) end
        t:ClearFocus()
    end
    if inPanel then ShowFooter(FN:MapPanelOpen()) end
end

-- EllesmereUI's Quest Tracker (with its Blizzard Skins+) shows a quest card of its own beside the
-- quest log instead of the game's quest tooltip (EllesmereUIQuestTracker.ShowQuestCard, standing
-- beside the log), always on the log's right, where the panel sits. While the panel is open it
-- stands beside the panel instead (one already up moves as the panel opens, and back as it
-- closes); while the panel has the cursor it is put away.
local cardHooked, cardMoving, cardSeen = false, false, false
local function QuestCards()
    local eqt = _G.EllesmereUIQuestTracker
    if type(eqt) == "table" and type(eqt.ShowQuestCard) == "function"
        and type(eqt.HideQuestCard) == "function" and type(eqt.QuestCardOwner) == "function" then
        return eqt
    end
end
-- The card for `row`'s quest `id`, standing beside `frame`.
local function CardBeside(eqt, row, id, frame)
    cardMoving = true
    pcall(eqt.ShowQuestCard, row, id, frame)
    cardMoving = false
end
-- Puts away a card up for a quest in the log (beside the log, or beside the panel).
local function HideQuestCard()
    local eqt = QuestCards()
    if not eqt then return end
    local owner, _, beside = eqt.QuestCardOwner()
    if owner and beside ~= nil and (beside == map.QuestLog or beside == _G.ForeverNodesOptions) then
        eqt.HideQuestCard(true)
    end
end
-- A card up for a quest in the log: beside the panel while it is open, beside the log otherwise.
local function PlaceQuestCard()
    local eqt = QuestCards()
    if not eqt then return end
    local owner, id, beside = eqt.QuestCardOwner()
    local panel = _G.ForeverNodesOptions
    if not (owner and id and beside ~= nil and panel) then return end
    local open = FN:MapPanelOpen()
    if open and beside == map.QuestLog then
        CardBeside(eqt, owner, id, panel)
    elseif not open and beside == panel then
        CardBeside(eqt, owner, id, map.QuestLog)
    end
end
local function HookQuestCard()
    local eqt = not cardHooked and QuestCards()
    if not eqt then return end
    cardHooked = true
    hooksecurefunc(eqt, "ShowQuestCard", function(row, id, beside)
        if cardMoving or beside == nil or beside ~= map.QuestLog then return end
        cardSeen = true -- (quest log rows get the card, not the game's tooltip)
        if inPanel then
            eqt.HideQuestCard(true)
        elseif FN:MapPanelOpen() and _G.ForeverNodesOptions then
            CardBeside(eqt, row, id, _G.ForeverNodesOptions)
        end
    end)
end

-- Back in the quest log: the quest the game's cursor is on gets its tooltip again, put away while
-- the panel had the cursor (EllesmereUI's card when the log uses it, else the quest's tooltip).
-- Never the row's own hover code, which is the game's (see SetQuestLog, Options.lua).
local function ShowQuestTip(row)
    if not (row and row:IsVisible() and InQuestLog(row)) then return end
    local id = row.questID
    if type(id) ~= "number" or (issecretvalue and issecretvalue(id)) then return end
    local eqt = cardSeen and QuestCards()
    if eqt then
        pcall(eqt.ShowQuestCard, row, id, map.QuestLog) -- (its hook stands it beside the panel)
        return
    end
    local link = GetQuestLink and GetQuestLink(id)
    if type(link) ~= "string" then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT") -- (QuestTooltip moves it clear of the panel)
    GameTooltip:SetHyperlink(link)
    GameTooltip:Show()
end
-- The quest log redraws its rows as quest data comes in (a reward's item loading, say), hiding
-- each one on the way, and EllesmereUI takes the card down with the row under the game's cursor;
-- the cursor doesn't hover that row again, so the card is put back while it is still on a quest.
local function KeepQuestCard()
    local eqt = cardSeen and QuestCards()
    if not eqt or eqt.QuestCardOwner() then return end
    local row = GameCursorButton()
    if row and row.questLogIndex then ShowQuestTip(row) end
end

local function Leave()
    if not inPanel then return end
    Release()
    inPanel = false
    StopRepeat()
    ClaimStick(false)
    hint:Hide()
    last = current
    SetCurrent(nil)
    ShowBadges(false)
    ShowFooter(false)
    ShowGameCursor(true)
    ShowQuestTip(GameCursorButton())
    if not InCombatLockdown() then Bind(false) end -- (in combat: once it is over, see Watch)
end

local function Enter()
    if inPanel or InCombatLockdown() then return end
    local rows, scroll = Rows()
    if #rows == 0 then return end
    local from = GameCursorButton()
    local _, y = from and from:GetCenter()
    inPanel = true
    ShowGameCursor(false)
    HideQuestCard()
    ClearOverrideBindings(ForeverNodesPadEnter) -- (the D-pad's right is the panel's now)
    enterBound = false
    Bind(true)
    ClaimStick(true)
    -- Back on what it was on last, where the list was left (scrolled only if that is out of
    -- view); the first time, or with that gone, the row nearest the game's cursor.
    if last and last:IsVisible() and Locate(rows, last) then
        SetCurrent(last, not (InList(last, scroll) and InView(last, scroll)) and scroll or nil)
    else
        SetCurrent(RowNearest(rows, y), scroll)
    end
    ShowBadges(true)
    ShowFooter(FN:MapPanelOpen())
    ShowHint(scroll)
end

local function Move(dr, dc)
    if not inPanel then return end
    if grabbed then
        if dc ~= 0 then Adjust(dc) return end
        Release() -- (up or down: done with it, and on to the next row)
    end
    local rows, scroll = Rows()
    local r, c = Locate(rows, current)
    if not r then
        SetCurrent(rows[1] and rows[1][1], scroll)
        return
    end
    if dc ~= 0 then
        local nc = c + dc
        if nc < 1 then
            Leave() -- back to the quest log
        elseif rows[r][nc] then
            SetCurrent(rows[r][nc], scroll)
            ShowBadges(true)
        end
        return
    end
    local next = rows[r + dr]
    if next then SetCurrent(NearestTo(next, (current:GetCenter())), scroll) end
    ShowBadges(true)
end

-- Held down, a D-pad direction moves again and again: a short wait, then steady steps.
local REPEAT_DELAY, REPEAT_EVERY = 0.35, 0.07
local held, heldNext -- the direction held ({ dr, dc }) and when it moves next
local repeater = CreateFrame("Frame")
repeater:Hide()
repeater:SetScript("OnUpdate", function()
    if not (held and inPanel) then
        held = nil
        repeater:Hide()
        return
    end
    local now = GetTime()
    if now >= heldNext then
        heldNext = now + REPEAT_EVERY
        Move(held[1], held[2])
    end
end)
function StopRepeat()
    held = nil
    repeater:Hide()
end
local function Direction(name, dr, dc)
    local b = CreateFrame("Button", name, UIParent)
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetScript("OnClick", function(_, _, down)
        if down then
            Move(dr, dc)
            held, heldNext = { dr, dc }, GetTime() + REPEAT_DELAY
            repeater:Show()
        elseif held and held[1] == dr and held[2] == dc then
            StopRepeat()
        end
    end)
end
Direction("ForeverNodesPadUp", -1, 0)
Direction("ForeverNodesPadDown", 1, 0)
Direction("ForeverNodesPadLeft", 0, -1)
Direction("ForeverNodesPadRight", 0, 1)
Click("ForeverNodesPadEnter", Enter)
Click("ForeverNodesPadPress", function()
    if not (inPanel and current and current:IsVisible()) then return end
    if grabbed then
        Release()
    elseif Grabbable(current) then
        Grab(current)
    elseif current.padStep then
        current.padStep(1) -- (a list of choices: the next one, without opening its menu)
    else
        current:Click("LeftButton")
    end
end):RegisterForClicks("AnyDown")

-- Tooltips beside the panel. The game opens the quest's tooltip to the right of the quest, which
-- is where the panel sits. While the panel has the cursor, any tooltip that isn't the panel's own
-- is hidden (the game shows the quest's again for the quest its own cursor is still on). With the
-- panel open otherwise, a tooltip spilling over it from its left moves to the panel's right,
-- level with what it belongs to (no higher than the panel's top).
local function Ours(frame)
    local panel = _G.ForeverNodesOptions
    for _ = 1, 15 do
        if not frame then return false end
        if frame == panel or frame == ForeverNodesWorldMapButton then return true end
        frame = frame.GetParent and frame:GetParent()
    end
    return false
end
-- (A tooltip holding the game's hidden "secret" content, like the minimap's tracking tooltip, can
-- give back secret numbers and answers even for where it is: those can't be tested or added up,
-- so anything secret leaves the tooltip alone.)
local isSecret = issecretvalue or function() return false end
local function Plain(...)
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        if v == nil or isSecret(v) then return false end
    end
    return true
end
local function Overlaps(a, b)
    local as, bs = a:GetEffectiveScale(), b:GetEffectiveScale()
    local al, ar, at, ab = a:GetLeft(), a:GetRight(), a:GetTop(), a:GetBottom()
    local bl, br, bt, bb = b:GetLeft(), b:GetRight(), b:GetTop(), b:GetBottom()
    if not Plain(as, bs, al, ar, at, ab, bl, br, bt, bb) then return false end
    return al * as < br * bs and ar * as > bl * bs and ab * as < bt * bs and at * as > bb * bs
end
local function QuestTooltip(tip)
    local shown = tip:IsShown()
    if not Plain(shown) or not shown then return end
    local owner = tip:GetOwner()
    if owner ~= nil and isSecret(owner) then return end
    if Ours(owner) then return end
    if inPanel then
        tip:Hide()
        return
    end
    local panel = _G.ForeverNodesOptions
    if not (owner and owner.GetLeft and panel and panel:IsShown() and FN.MapPanelOpen and FN:MapPanelOpen()) then return end
    local ownerLeft, panelLeft = owner:GetLeft(), panel:GetLeft()
    local os, ps = owner:GetEffectiveScale(), panel:GetEffectiveScale()
    if not Plain(ownerLeft, panelLeft, os, ps) or ownerLeft * os >= panelLeft * ps then return end
    if not Overlaps(tip, panel) then return end
    local ownerTop, panelTop, ts = owner:GetTop(), panel:GetTop(), tip:GetEffectiveScale()
    if not Plain(ownerTop, panelTop, ts) then return end
    local dy = math.min(0, (ownerTop * os - panelTop * ps) / ts)
    tip:ClearAllPoints()
    tip:SetPoint("TOPLEFT", panel, "TOPRIGHT", 8, dy)
end

-- A few times a second while the map is open: whether the panel may have the cursor, D-pad
-- right from the quest log, and the cursor still on something after the panel changed.
local watch, since = CreateFrame("Frame"), 0
local function Watch()
    local controls = GamepadMode and GamepadMode.FrameControlsManager
    local usable = FN.padUI and map:IsShown() and #Rows() > 0 -- (the panel's, or the map's button)
        and not (controls and controls.isUIFocused == false)
        and not (map.IsMapFocused and map:IsMapFocused())
    if inPanel and not usable then Leave() end
    if inPanel then
        local rows, scroll = Rows()
        if grabbed and grabbed ~= current then Release() end
        if not Locate(rows, current) then -- (the page changed under it, or it went away)
            Release()
            SetCurrent(rows[1] and rows[1][1], scroll)
        elseif current then
            PlaceOutline(current)
        end
        ShowHint(scroll)
        DimGameFooters(true)
        ShowBadges(true)
        local open = FN:MapPanelOpen() -- ("A Select B Back" only with the panel: not on the button)
        if open ~= footer:IsShown() then ShowFooter(open) end
    end
    -- (EllesmereUI's quest card: away in the panel, else beside the panel while it is open)
    if inPanel then
        HideQuestCard()
    else
        PlaceQuestCard()
        if usable then KeepQuestCard() end
    end
    -- (the quest's tooltip, should the game have shown or kept it in a way the hook missed: one
    -- already up when the panel opened, say)
    QuestTooltip(GameTooltip)
    if InCombatLockdown() then return end
    if navBound and not inPanel then Bind(false) end
    local enter = usable and not inPanel and InQuestLog(GameCursorButton()) or false
    if enter ~= enterBound then
        if enter then
            SetOverrideBindingClick(ForeverNodesPadEnter, true, "PADDRIGHT", "ForeverNodesPadEnter", "LeftButton")
        else
            ClearOverrideBindings(ForeverNodesPadEnter)
        end
        enterBound = enter
    end
end
watch:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < 0.1 then return end
    since = 0
    Watch()
    -- let go once nothing is bound and the map is closed: nothing to watch
    if not (inPanel or navBound or enterBound) and not map:IsShown() then watch:Hide() end
end)
watch:Hide()

-- A fight starting: everything is let go while bindings can still change (they can't once it
-- has started), so the D-pad and A (jump) are never held by a panel the player can't use then.
local fight = CreateFrame("Frame")
fight:SetScript("OnEvent", function()
    Leave()
    if navBound then Bind(false) end
    if enterBound then
        ClearOverrideBindings(ForeverNodesPadEnter)
        enterBound = false
    end
end)

-- The game just bound `key` for its own controls (it does so again as its windows and focus
-- change, and the newest binding of a key wins): ours are put back on top while they are ours.
local NAV_KEYS = { PADDUP = "ForeverNodesPadUp", PADDDOWN = "ForeverNodesPadDown",
    PADDLEFT = "ForeverNodesPadLeft", PADDRIGHT = "ForeverNodesPadRight", PAD1 = "ForeverNodesPadPress",
    PAD3 = "ForeverNodesPadSort", PAD4 = "ForeverNodesPadTrainers",
    PADLSHOULDER = "ForeverNodesPadPrevTab", PADRSHOULDER = "ForeverNodesPadNextTab" }
local function Reassert(owner, _, key)
    if owner ~= UIParent or InCombatLockdown() then return end
    if navBound and NAV_KEYS[key] then
        SetOverrideBindingClick(ForeverNodesPadUp, true, key, NAV_KEYS[key], "LeftButton")
    elseif enterBound and key == "PADDRIGHT" then
        SetOverrideBindingClick(ForeverNodesPadEnter, true, "PADDRIGHT", "ForeverNodesPadEnter", "LeftButton")
    end
    if FN.PadReassertTriggers then FN:PadReassertTriggers(key) end -- (RT / LT, Buttons.lua)
end

-- Called once at login (Buttons.lua, FN:SetupButtons).
function FN:SetupGamepad()
    map = WorldMapFrame
    if not (map and FN.padUI) then return end
    map:HookScript("OnShow", function()
        HookQuestCard() -- (once, should EllesmereUI's tracker have come later)
        watch:Show()
    end)
    fight:RegisterEvent("PLAYER_REGEN_DISABLED")
    -- The quest's tooltip: away while the panel has the cursor (the game shows it again for the
    -- quest its own cursor is still on), clear of the panel while it is open (QuestTooltip), and
    -- the same for EllesmereUI's quest card.
    GameTooltip:HookScript("OnShow", QuestTooltip)
    HookQuestCard()
    hooksecurefunc("SetOverrideBindingClick", Reassert)
end
