-- aimbot.lua: toggle (key "aimbot" in config.lua, default F11)
--   ON : equips a rifle and turns aim assist on. While you hold the aim key
--        (config aimbot.holdKey, default right mouse) your view snaps to the closest
--        player near your crosshair.
--   OFF: removes the rifle ("Delete Weapon") and turns aim assist off.
-- Only meant for private lobbies where everyone's in on it.
local MM = MM
local Log, Vec, Dirs = MM.Log, MM.Vec, MM.Dirs
local cfg = MM.Cfg.aimbot or {}
local FOV = cfg.fov or 30                 -- degrees around the crosshair
local RANGE = cfg.range or 6000
local HEAD = cfg.headOffset or 60         -- aim this many units above the player's center
local SMOOTH = cfg.smooth or 0.5          -- 0..1, 1 = instant snap
local HOLD = cfg.holdKey or "RightMouseButton"   -- UE key name; "" = always on
local RIFLE = cfg.weapon or "/Game/Items/Guns/Rifle/DA_Rifle.DA_Rifle"

local AB = { on = false, prevItem = nil, logged = false }

local function Angle(a) return (a + 180) % 360 - 180 end

local function FindTarget(me, pc)
    local eye = MM.CamLoc(pc, me)
    local fwd = Dirs(MM.CamRot(pc))
    local best, bestAngle, bestPoint
    for _, m in ipairs(MM.Players()) do
        do
            local alive = true
            pcall(function() alive = m.Alive ~= false end)
            if alive then
                local p = m:K2_GetActorLocation()
                local t = Vec(p.X, p.Y, p.Z + HEAD)
                local v = Vec(t.X - eye.X, t.Y - eye.Y, t.Z - eye.Z)
                local dist = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
                if dist > 1 and dist < RANGE then
                    local dot = (v.X * fwd.X + v.Y * fwd.Y + v.Z * fwd.Z) / dist
                    local ang = math.deg(math.acos(math.max(-1, math.min(1, dot))))
                    if ang < FOV and (not bestAngle or ang < bestAngle) then
                        best, bestAngle, bestPoint = m, ang, t
                    end
                end
            end
        end
    end
    return best, bestPoint, eye
end

local function AimTick()
    local me, pc = MM.GetPawn()
    if not me or not pc then return end
    local holding = HOLD == "" or MM.KeyDown(pc, HOLD)
    local target, point, eye
    if holding then target, point, eye = FindTarget(me, pc) end
    -- diagnostics every ~2 s while on
    AB.tick = (AB.tick or 0) + 1
    if AB.tick % 120 == 1 then
        local n = 0
        n = #MM.Players()
        Log(string.format("aimbot: holding=%s players=%d target=%s", tostring(holding), n,
            target and target:GetFName():ToString() or "none"))
    end
    if not target then return end

    local dx, dy, dz = point.X - eye.X, point.Y - eye.Y, point.Z - eye.Z
    local wantYaw = math.deg(math.atan(dy, dx))
    local wantPitch = math.deg(math.atan(dz, math.sqrt(dx * dx + dy * dy)))
    local cur = MM.CamRot(pc)
    local rot = {
        Pitch = cur.Pitch + Angle(wantPitch - cur.Pitch) * SMOOTH,
        Yaw = cur.Yaw + Angle(wantYaw - cur.Yaw) * SMOOTH,
        Roll = 0,
    }
    -- The game drives its own camera, so set both the controller and the camera component.
    pcall(function() pc:SetControlRotation(rot) end)
    pcall(function() me.Camera:K2_SetWorldRotation(rot, false, {}, true) end)
    if not AB.logged then
        AB.logged = true
        Log("aimbot: locking on " .. target:GetFName():ToString())
    end
end

MM.Every(16, function() if AB.on then AimTick() end end)

local function ItemIndex(path)
    for i, p in ipairs(MM.ITEMS) do if p == path then return i end end
    return nil
end

local function Toggle()
    local pawn = MM.GetPawn()
    if not pawn then Log("no pawn") return end
    AB.on = not AB.on
    AB.logged = false
    if AB.on then
        AB.prevItem = MM.State.itemIndex
        local idx = ItemIndex(RIFLE)
        if idx then
            MM.State.itemIndex = idx
            MM.actions.giveItem()
            MM.State.itemIndex = AB.prevItem
        else
            Log("aimbot: rifle not in config items list: " .. RIFLE)
        end
    else
        local data = MM.actions.loadItemData(RIFLE)
        if data then MM.Call(pawn, "Delete Weapon", data) end
    end
    Log("aimbot = " .. tostring(AB.on) .. (HOLD ~= "" and (" (hold " .. HOLD .. " to aim)") or ""))
end

MM.actions.aimbot = Toggle
MM.Aimbot = { IsOn = function() return AB.on end }
