-- god.lua: god mode toggle (key "godMode" in config.lua, default F9)
--   * zeroes incoming damage in the game's damage functions for YOUR character:
--       Take Damage(Stamina, Health, Effect, Stun, Orientation)
--       Hit Health(Health, Stun, Orientation)
--       Hit Stamina(Value, Exhaust, Orientation, Recover)
--       Net Deal Damage(Victim, Health, Stamina, ...)  (runs on the host when someone hits you)
--   * keeps your Health and Stamina topped up and blocks fall damage.
-- As a client this only changes what runs on your machine. If the host decides damage,
-- you may still be hit there; test it with a friend.
local MM = MM
local Log = MM.Log
local G = { on = false, hooked = false, maxHealth = nil, maxStamina = nil }

local function IsMe(obj)
    local me = MM.GetPawn()
    return me and obj and obj:IsValid() and obj:GetAddress() == me:GetAddress()
end

local function Zero(...)
    for _, p in ipairs({ ... }) do pcall(function() p:set(0) end) end
end

local function Hook(fn, cb)
    local ok, err = pcall(RegisterHook, "/Game/Character/Mec.Mec_C:" .. fn, cb)
    if not ok then Log("god: hook " .. fn .. " failed: " .. tostring(err)) end
    return ok
end

local function EnsureHooks()
    if G.hooked then return end
    local n = 0
    if Hook("Take Damage", function(self, stamina, health, effect, stun)
        if G.on and IsMe(self:get()) then Zero(stamina, health, stun) end
    end) then n = n + 1 end
    if Hook("Hit Health", function(self, health, stun)
        if G.on and IsMe(self:get()) then Zero(health, stun) end
    end) then n = n + 1 end
    if Hook("Hit Stamina", function(self, value)
        if G.on and IsMe(self:get()) then Zero(value) end
    end) then n = n + 1 end
    if Hook("Net Deal Damage", function(self, victim, health, stamina, effect, stun)
        if G.on and IsMe(victim:get()) then Zero(health, stamina, stun) end
    end) then n = n + 1 end
    G.hooked = n > 0
    Log("god: " .. n .. "/4 damage hooks registered")
end

local function Toggle()
    local pawn = MM.GetPawn()
    if not pawn then Log("no pawn") return end
    EnsureHooks()
    G.on = not G.on
    if G.on then
        pcall(function() G.maxHealth = math.max(pawn.Health or 0, G.maxHealth or 0) end)
        pcall(function() G.maxStamina = math.max(pawn.Stamina or 0, G.maxStamina or 0) end)
    end
    Log(string.format("god mode = %s (health %s, stamina %s, host=%s)", tostring(G.on),
        tostring(G.maxHealth), tostring(G.maxStamina), tostring(pawn:HasAuthority())))
end

-- keep health/stamina full and fall damage off while on
LoopAsync(200, function()
    if G.on then
        ExecuteInGameThread(function()
            local pawn = MM.GetPawn()
            if not pawn then return end
            MM.Protect(0.5)
            pcall(function()
                if G.maxHealth and G.maxHealth > 0 and pawn.Health < G.maxHealth then pawn.Health = G.maxHealth end
                if G.maxStamina and G.maxStamina > 0 and pawn.Stamina < G.maxStamina then pawn.Stamina = G.maxStamina end
            end)
        end)
    end
    return false
end)

MM.actions.godMode = Toggle
MM.God = { IsOn = function() return G.on end }
