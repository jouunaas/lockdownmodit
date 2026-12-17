-- fish.lua: slap the player you are looking at with a fish.
--
-- The game sends this one from the ATTACKER: "Net Deal Fish(Victim, Fish)" where
-- Victim is the target pawn and Fish is an int (fish type). Because the attacker
-- sends it, a CLIENT can target other players with it (unlike grab/throw, which
-- drive the victim's pawn and need the host). Whether the host accepts it is only
-- known by testing with a friend in the lobby.
--
-- Key: "fishSlap" (config.lua, default C).
local MM = MM
local Log, Call, Vec, Dirs = MM.Log, MM.Call, MM.Vec, MM.Dirs
local cfg = MM.Cfg.fish or {}
local FISH_ID = cfg.fishId or 0            -- which fish/int to send (0 = default)
local MAX_RANGE = cfg.maxRange or (MM.Cfg.grab and MM.Cfg.grab.maxRange) or 4000
local MAX_ANGLE = cfg.maxAngle or (MM.Cfg.grab and MM.Cfg.grab.maxAngle) or 20

-- Find the player closest to your crosshair (same idea as grab, kept local here
-- because main.lua does not export FindLookedAtPlayer).
local function LookedAtPlayer()
    local me, pc = MM.GetPawn()
    if not me or not pc then return nil end
    local eye = MM.CamLoc(pc, me)
    local fwd = Dirs(MM.CamRot(pc))
    local best, bestAngle, bestDist
    for _, m in ipairs(MM.Players()) do
        if m:GetAddress() ~= me:GetAddress() then      -- don't target yourself
            local p = m:K2_GetActorLocation()
            local v = Vec(p.X - eye.X, p.Y - eye.Y, p.Z - eye.Z)
            local dist = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
            if dist > 1 and dist < MAX_RANGE then
                local dot = (v.X * fwd.X + v.Y * fwd.Y + v.Z * fwd.Z) / dist
                local angle = math.deg(math.acos(math.max(-1, math.min(1, dot))))
                if angle < MAX_ANGLE and (not bestAngle or angle < bestAngle) then
                    best, bestAngle, bestDist = m, angle, dist
                end
            end
        end
    end
    return best, bestDist
end

local function FishSlap()
    local me = MM.GetPawn()
    if not me then Log("fish: no pawn") return end
    local target, dist = LookedAtPlayer()
    if not target then Log("fish: no player under crosshair") return end
    local ok, err = pcall(function() Call(me, "Net Deal Fish", target, FISH_ID) end)
    if ok then
        Log(string.format("fish: slapped %s at %.0f units (fish=%d)",
            target:GetFName():ToString(), dist or 0, FISH_ID))
    else
        Log("fish: Net Deal Fish failed: " .. tostring(err))
    end
end

MM.actions.fishSlap = FishSlap
MM.Fish = { Slap = FishSlap }
