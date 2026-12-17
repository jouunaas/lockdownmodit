-- protect.lua: stop other players (e.g. a host running a grab/throw mod) from moving you.
-- Toggle with key "antiGrab" (config.lua, default L). On by default (protect.enabled).
--
-- Your own client owns your position, so a host can only move you by sending you
-- teleports ("All TP" multicast) or launching you. We:
--   * count "All TP" calls that arrive for YOUR character. One teleport is allowed (the
--     game uses it at round start, F3 uses it too). 3+ within a second = being grabbed:
--     we put you back where you were before it started and keep you there briefly.
--   * cap sudden extreme velocities (being thrown) when you're not in noclip.
-- The hook is on an RPC (runs on the game thread), never on Mec_C movement functions.
local MM = MM
local Log, Vec = MM.Log, MM.Vec
local cfg = MM.Cfg.protect or {}
local BURST = cfg.burstCount or 3          -- teleports within WINDOW seconds = grab
local WINDOW = cfg.burstWindow or 1.0
local FASTBURST = cfg.fastBurstCount or 2  -- this many within FASTWINDOW = grab (quicker reaction)
local FASTWINDOW = cfg.fastBurstWindow or 0.4
local HOLD = cfg.holdSeconds or 1.5        -- keep you pinned this long after a grab
local MAX_H = cfg.maxHorizontalSpeed or 2500
local MAX_UP = cfg.maxUpSpeed or 1500

local P = {
    on = cfg.enabled ~= false,
    now = 0,            -- seconds, advanced by our own timer (os.clock is CPU time)
    tps = {},           -- times of recent All TP calls for us
    safePos = nil,      -- where we were before the burst
    pinUntil = 0,
    lastPos = nil,
    blocked = 0,
}

MM.Every(50, function() P.now = P.now + 0.05 end)

local function IsMe(obj)
    local me = MM.GetPawn()
    return me and obj and obj:IsValid() and obj:GetAddress() == me:GetAddress()
end

-- Remember a "safe" position a little behind real time (before any grab starts).
MM.Every(250, function()
    if not P.on then return end
    local me = MM.GetPawn()
    if not me then return end
    if P.now >= P.pinUntil and #P.tps == 0 then P.lastPos = me:K2_GetActorLocation() end
end)

local hooked = false
local function EnsureHook()
    if hooked then return end
    local ok, err = pcall(RegisterHook, "/Game/Character/Mec.Mec_C:All TP", function(self)
        if not P.on then return end
        local obj = self:get()
        if not IsMe(obj) then return end
        -- drop entries older than WINDOW
        local keep = {}
        for _, t in ipairs(P.tps) do if P.now - t < WINDOW then table.insert(keep, t) end end
        table.insert(keep, P.now)
        P.tps = keep
        -- fast burst: FASTBURST teleports inside the shorter FASTWINDOW (reacts in ~2 frames)
        local fast = 0
        for _, t in ipairs(keep) do if P.now - t < FASTWINDOW then fast = fast + 1 end end
        if #keep >= BURST or fast >= FASTBURST then
            if P.now >= P.pinUntil then
                P.safePos = P.lastPos
                P.blocked = P.blocked + 1
                Log("protect: grab detected (" .. #keep .. " tp/" .. WINDOW .. "s, " .. fast
                    .. " tp/" .. FASTWINDOW .. "s) -> holding, blocked=" .. P.blocked)
            end
            P.pinUntil = P.now + HOLD
        end
    end)
    hooked = ok
    if ok then Log("protect: All TP hook registered")
    elseif not P.loggedFail then P.loggedFail = true; Log("protect: hook not ready yet (retrying): " .. tostring(err)) end
end

-- Pin & velocity cap, every frame.
MM.Every(16, function()
    if not P.on then return end
    local me = MM.GetPawn()
    if not me then return end
    -- clear stale teleport history
    if #P.tps > 0 and P.now - P.tps[#P.tps] > WINDOW then P.tps = {} end

    if P.now < P.pinUntil and P.safePos then
        me:K2_SetActorLocation(P.safePos, false, {}, true)
        pcall(function() me.RootComponent:SetPhysicsLinearVelocity(Vec(0, 0, 0), false, FName("None")) end)
        return
    end

    if MM.State.noclip then return end
    local body = me.RootComponent
    if not body or not body:IsValid() then return end
    local ok, v = pcall(function() return body:GetPhysicsLinearVelocity(FName("None")) end)
    if not ok or not v then return end
    local h = math.sqrt(v.X * v.X + v.Y * v.Y)
    if h > MAX_H or v.Z > MAX_UP then
        local k = h > MAX_H and (MAX_H / h) or 1
        pcall(function()
            body:SetPhysicsLinearVelocity(Vec(v.X * k, v.Y * k, math.min(v.Z, MAX_UP)), false, FName("None"))
        end)
    end
end)

local function Toggle()
    P.on = not P.on
    P.tps, P.pinUntil = {}, 0
    if P.on then EnsureHook() end
    Log("anti-grab = " .. tostring(P.on))
end

-- Mec_C class exists only after a map loads; try now and again shortly.
if P.on then
    pcall(EnsureHook)
    MM.Every(2000, function() if P.on and not hooked then EnsureHook() end end)
end

MM.actions.antiGrab = Toggle
MM.AntiGrab = {
    IsOn = function() return P.on end,
    Blocked = function() return P.blocked end,
}
