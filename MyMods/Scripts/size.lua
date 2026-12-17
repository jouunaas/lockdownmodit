-- size.lua: make yourself bigger / smaller (steps from config.lua: size.steps)
-- Scales your own actor (physics sphere, colliders, meshes). Actor scale is not
-- replicated by this game, so other players most likely still see you at normal size.
local MM = MM
local Log, Vec = MM.Log, MM.Vec
local cfg = MM.Cfg.size or {}
local steps = cfg.steps or { 0.1, 0.2, 0.5, 1, 2, 3 }

local function IndexOf(value)
    local best, bestDiff = 1, math.huge
    for i, s in ipairs(steps) do
        local d = math.abs(s - value)
        if d < bestDiff then best, bestDiff = i, d end
    end
    return best
end

local defaultIndex = IndexOf(cfg.default or 1)
MM.State.sizeIndex = MM.State.sizeIndex or defaultIndex

local function Current() return steps[MM.State.sizeIndex] end

-- First person: the camera height comes from the game's own "Head Height" value, not
-- from the actor scale, so scaling alone barely shows. Scale that value too.
local function Apply()
    local pawn = MM.GetPawn()
    if not pawn then return end
    local s = Current()
    local addr = pawn:GetAddress()
    if MM.State.sizePawn ~= addr or not MM.State.baseHeadHeight then
        local ok, h = pcall(function() return pawn["Head Height"] end)
        MM.State.baseHeadHeight = (ok and type(h) == "number" and h > 0) and h or nil
    end
    pcall(function() pawn:SetActorScale3D(Vec(s, s, s)) end)
    if MM.State.baseHeadHeight then
        pcall(function() pawn["Head Height"] = MM.State.baseHeadHeight * s end)
    end
    MM.State.sizePawn = addr
    local ok, sc = pcall(function() return pawn:GetActorScale3D() end)
    Log(string.format("size applied: scale=%s headHeight=%s",
        ok and string.format("%.2f", sc.X) or "?", tostring(MM.State.baseHeadHeight and MM.State.baseHeadHeight * s)))
end

local function SetIndex(i)
    MM.State.sizeIndex = math.max(1, math.min(#steps, i))
    MM.Protect(2)   -- changing size can make you drop; skip fall damage
    Apply()
    Log("size = " .. Current() .. "x")
end

MM.actions.sizeUp    = function() SetIndex(MM.State.sizeIndex + 1) end
MM.actions.sizeDown  = function() SetIndex(MM.State.sizeIndex - 1) end
MM.actions.sizeReset = function() SetIndex(defaultIndex) end

MM.Size = {
    steps = steps,
    Current = Current,
    Label = function() return Current() .. "x" end,
    Step = function(dir) SetIndex(MM.State.sizeIndex + dir) end,
}

-- Re-apply after respawn (new pawn) if you're not normal size.
LoopAsync(500, function()
    ExecuteInGameThread(function()
        if Current() == 1 then return end
        local pawn = MM.GetPawn()
        if pawn and pawn:GetAddress() ~= MM.State.sizePawn then Apply() end
    end)
    return false
end)
