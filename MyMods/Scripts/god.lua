-- god.lua: god mode toggle (key "godMode" in config.lua, default F9)
--   Keeps your Health and Stamina at full, 20 times a second.
--   No damage hooks (they crashed the game, see main.lua "Fall safety"), so a hit big
--   enough to kill you in one go can still kill you, and if the host decides your
--   health, the host's value wins. Test it with a friend.
local MM = MM
local Log = MM.Log
local G = { on = false, hooked = false, maxHealth = nil, maxStamina = nil }

-- No RegisterHook on Mec_C damage functions: some of them may run on the async physics
-- thread, and Lua hooks from there crash UE4SS (see main.lua "Fall safety").
local function EnsureHooks() end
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
MM.Every(50, function()
    if G.on then
        do
            local pawn = MM.GetPawn()
            if not pawn then return end
            MM.Protect(0.5)
            pcall(function()
                if G.maxHealth and G.maxHealth > 0 and pawn.Health < G.maxHealth then pawn.Health = G.maxHealth end
                if G.maxStamina and G.maxStamina > 0 and pawn.Stamina < G.maxStamina then pawn.Stamina = G.maxStamina end
            end)
        end
    end
end)

MM.actions.godMode = Toggle
MM.God = { IsOn = function() return G.on end }
