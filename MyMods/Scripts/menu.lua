-- menu.lua: in-game menu as 3D text floating in front of your camera.
--   Ins open/close, Up/Down select, Left/Right change, Enter activate (keys in config.lua)
-- UE4SS Lua can't draw a 2D overlay, so this uses TextRenderActors (only you see them).
-- Four columns (marker | name | value | key), each its own text actor, so rows line up
-- even though the font isn't monospaced.
local MM = MM
local Log, Vec, Dirs = MM.Log, MM.Vec, MM.Dirs
local cfg = MM.Cfg.menu or {}
local K = MM.Cfg.keys or {}
local A = MM.actions
local TAG = 7333   -- marker in TranslucencySortPriority so we only ever remove our own text

local M = { open = false, sel = 1, cols = nil }

---------------------------------------------------------------------------
-- Key labels from config.lua
---------------------------------------------------------------------------
local PRETTY = {
    PAGE_UP = "PgUp", PAGE_DOWN = "PgDn", CONTROL = "Ctrl", SHIFT = "Shift", ALT = "Alt",
    INS = "Ins", DEL = "Del", HOME = "Home", RETURN = "Enter", UP_ARROW = "Up",
    DOWN_ARROW = "Down", LEFT_ARROW = "Left", RIGHT_ARROW = "Right",
}
local function KeyName(action)
    local spec = K[action]
    if not spec or spec == "" then return "" end
    local parts = {}
    for p in spec:gmatch("[^+]+") do
        p = p:upper():gsub("%s", "")
        table.insert(parts, PRETTY[p] or p)
    end
    return table.concat(parts, "+")
end
local function Keys(...)
    local out = {}
    for _, a in ipairs({ ... }) do
        local k = KeyName(a)
        if k ~= "" then table.insert(out, k) end
    end
    return table.concat(out, " / ")
end

local function onoff(b) return b and "ON" or "OFF" end
local function itemName() return (MM.ShortName(MM.ITEMS[MM.State.itemIndex]):gsub("^DA_", "")) end

---------------------------------------------------------------------------
-- Entries: name, value(), key text, change(dir) for Left/Right, enter() for Enter
-- section = header line printed above the entry
---------------------------------------------------------------------------
local ENTRIES = {
    { section = "MOVEMENT" },
    { name = "Noclip", value = function() return onoff(MM.State.noclip) end, key = Keys("noclip"),
      enter = function() A.noclip() end, change = function() A.noclip() end },
    { name = "Fly speed", value = function() return tostring(MM.NoclipSpeed()) end, key = "Left / Right",
      change = function(d) MM.SetNoclipSpeed(math.max(200, math.min(10000, MM.NoclipSpeed() + d * 200))) end },
    { name = "Size", value = function() return MM.Size and MM.Size.Label() or "?" end,
      key = Keys("sizeUp", "sizeDown", "sizeReset"),
      change = function(d) if MM.Size then MM.Size.Step(d) end end,
      enter = function() if A.sizeReset then A.sizeReset() end end },
    { name = "Teleport to spawn", value = function() return "" end, key = Keys("teleport"),
      enter = function() A.teleport() end },
    { name = "Respawn", value = function() return "" end, key = Keys("respawn"),
      enter = function() A.respawn() end },

    { section = "BUILD" },
    { name = "Build mode", value = function() return onoff(MM.Build and MM.Build.IsOn()) end, key = Keys("buildMode"),
      enter = function() MM.Build.Toggle() end, change = function() MM.Build.Toggle() end },
    { name = "Piece", value = function() return MM.Build and MM.Build.PieceName() or "?" end, key = Keys("buildPiece"),
      change = function(d) MM.Build.StepPiece(d) end },
    { name = "Place / rotate / undo", value = function() return "" end,
      key = Keys("buildPlace", "buildRotate", "buildUndo"),
      enter = function() if not MM.Build.IsOn() then MM.Build.Toggle() end; A.buildPlace() end },
    { name = "Remove all builds", value = function() return tostring(MM.Build and MM.Build.Count() or 0) end,
      key = Keys("buildClearAll"), enter = function() MM.Build.ClearAll() end },

    { section = "ITEMS" },
    { name = "Item", value = itemName, key = Keys("prevItem", "nextItem"),
      change = function(d) if d > 0 then A.nextItem() else A.prevItem() end end },
    { name = "Give to hand", value = function() return "" end, key = Keys("giveItem"),
      enter = function() A.giveItem() end },
    { name = "Drop on floor", value = function() return "" end, key = Keys("floorItem"),
      enter = function() A.floorItem() end },

    { section = "COMBAT" },
    { name = "God mode", value = function() return onoff(MM.God and MM.God.IsOn()) end, key = Keys("godMode"),
      enter = function() A.godMode() end, change = function() A.godMode() end },
    { name = "Aimbot + rifle", value = function() return onoff(MM.Aimbot and MM.Aimbot.IsOn()) end, key = Keys("aimbot"),
      enter = function() A.aimbot() end, change = function() A.aimbot() end },

    { section = "PLAYERS" },
    { name = "Anti-grab protection", value = function() return onoff(MM.AntiGrab and MM.AntiGrab.IsOn()) end,
      key = Keys("antiGrab"), enter = function() A.antiGrab() end, change = function() A.antiGrab() end },
    { name = "Grab / release player", value = function() return MM.State.grabbed and "HOLDING" or "" end,
      key = Keys("grab"), enter = function() A.grab() end },
    { name = "Throw held player", value = function() return "" end,
      key = Keys("throw"), enter = function() A.throw() end },
    { name = "Fish slap (crosshair)", value = function() return "" end,
      key = Keys("fishSlap"), enter = function() A.fishSlap() end },
}

-- indices of selectable rows
local SELECTABLE = {}
for i, e in ipairs(ENTRIES) do if not e.section then table.insert(SELECTABLE, i) end end
local function Selected() return ENTRIES[SELECTABLE[M.sel]] end

---------------------------------------------------------------------------
-- Text for the four columns
---------------------------------------------------------------------------
local function Columns()
    local mark, name, value, key = {}, {}, {}, {}
    local function row(a, b, c, d)
        mark[#mark + 1], name[#name + 1], value[#value + 1], key[#key + 1] = a, b, c, d
    end
    row("", "MYMODS", "", "")
    row("", "", "", "")
    local selIndex = SELECTABLE[M.sel]
    for i, e in ipairs(ENTRIES) do
        if e.section then
            row("", "- " .. e.section .. " -", "", "")
        else
            local ok, v = pcall(e.value)
            row(i == selIndex and ">" or "", e.name, ok and tostring(v) or "?", e.key or "")
        end
    end
    row("", "", "", "")
    row("", "Up/Down: select    Left/Right: change", "", "")
    row("", "Enter: use    " .. Keys("menu") .. ": close    Ctrl+R: reload", "", "")
    local function join(t)
        for i, s in ipairs(t) do if s == "" then t[i] = " " end end   -- keep empty lines
        return table.concat(t, "<br>")
    end
    return join(mark), join(name), join(value), join(key)
end

---------------------------------------------------------------------------
-- Text actors
---------------------------------------------------------------------------
-- Horizontal offset of each column (scaled with text size) and its color.
local S = (cfg.textSize or 3.2) / 3.2
local COLS = {
    { x = -38 * S, color = { R = 90,  G = 220, B = 255, A = 255 } },  -- marker
    { x = -35 * S, color = { R = 255, G = 230, B = 120, A = 255 } },  -- name
    { x =  -2 * S, color = { R = 255, G = 255, B = 255, A = 255 } },  -- value
    { x =  16 * S, color = { R = 160, G = 160, B = 160, A = 255 } },  -- key
}

local function SpawnText(color)
    local world = MM.GetWorld()
    local cls = StaticFindObject("/Script/Engine.TextRenderActor")
    if not world or not cls or not cls:IsValid() then return nil end
    local a = world:SpawnActor(cls, Vec(0, 0, 0), { Pitch = 0, Yaw = 0, Roll = 0 })
    if not a or not a:IsValid() then return nil end
    a:SetActorEnableCollision(false)
    local t = a.TextRender
    pcall(function() t:SetTranslucentSortPriority(TAG) end)
    pcall(function() t:SetHorizontalAlignment(0) end)   -- left: every row starts at the same x
    pcall(function() t:SetVerticalAlignment(0) end)     -- top: every column starts at the same y
    pcall(function() t:SetWorldSize(cfg.textSize or 3.2) end)
    pcall(function() t:SetTextRenderColor(color) end)
    return a
end

local function Refresh()
    if not M.cols then return end
    local texts = { Columns() }
    for i, r in ipairs(M.cols) do
        local a = MM.Deref(r)
        if a then pcall(function() a.TextRender:K2_SetText(FText(texts[i])) end) end
    end
end

local function Follow()
    if not M.cols then return end
    local pawn, pc = MM.GetPawn()
    if not pawn then return end
    local rot = MM.CamRot(pc)
    local eye = MM.CamLoc(pc, pawn)
    local fwd, right = Dirs(rot)
    local p, y = math.rad(rot.Pitch), math.rad(rot.Yaw)
    local up = Vec(-math.sin(p) * math.cos(y), -math.sin(p) * math.sin(y), math.cos(p))
    local d = cfg.distance or 80
    local top = 24 * S                       -- menu starts a bit above the crosshair
    -- TextRender faces +X, so turn it back toward the camera
    local r = { Pitch = -rot.Pitch, Yaw = rot.Yaw + 180, Roll = 0 }
    for i, ref in ipairs(M.cols) do
        local a = MM.Deref(ref)
        if a then
            local x = COLS[i].x
            a:K2_SetActorLocationAndRotation(Vec(
                eye.X + fwd.X * d + right.X * x + up.X * top,
                eye.Y + fwd.Y * d + right.Y * x + up.Y * top,
                eye.Z + fwd.Z * d + right.Z * x + up.Z * top), r, false, {}, true)
        end
    end
end

local ticks = 0
MM.Every(16, function()
    if M.open then
        ticks = ticks + 1
        local refresh = ticks % 15 == 0   -- ~4x a second, picks up hotkey changes
        pcall(Follow)
        if refresh then pcall(Refresh) end
    end
    return false
end)

local function Close()
    for _, r in ipairs(M.cols or {}) do
        local a = MM.Deref(r)
        if a then pcall(function() a:K2_DestroyActor() end) end
    end
    M.cols, M.open = nil, false
end

A.menu = function()
    if M.open then Close() return end
    M.cols = {}
    for _, c in ipairs(COLS) do
        local a = SpawnText(c.color)
        if not a then Log("menu: could not create text") Close() return end
        table.insert(M.cols, MM.Ref(a))
    end
    M.open = true
    Refresh(); Follow()
end

local function Run(fn, ...)
    if fn then
        local ok, err = pcall(fn, ...)
        if not ok then Log("menu action failed: " .. tostring(err)) end
    end
    Refresh()
end

A.menuUp     = function() if M.open then M.sel = (M.sel - 2) % #SELECTABLE + 1; Refresh() end end
A.menuDown   = function() if M.open then M.sel = M.sel % #SELECTABLE + 1; Refresh() end end
A.menuLeft   = function() if M.open then Run(Selected().change, -1) end end
A.menuRight  = function() if M.open then Run(Selected().change, 1) end end
A.menuSelect = function() if M.open then local e = Selected(); Run(e.enter or e.change, 1) end end

-- After a hot reload: remove menu text left by the previous run (ours only: by TAG,
-- or the old single-actor menu whose text started with "[MyMods]").
ExecuteInGameThread(function()
    for _, a in ipairs(FindAllOf("TextRenderActor") or {}) do
        pcall(function()
            local t = a.TextRender
            if t.TranslucencySortPriority == TAG or t.Text:ToString():sub(1, 8) == "[MyMods]" then
                a:K2_DestroyActor()
            end
        end)
    end
end)
