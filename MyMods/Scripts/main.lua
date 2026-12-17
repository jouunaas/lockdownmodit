-- MyMods for LOCKDOWN Protocol (UE 5.5, UE4SS v4.0.0)
-- Class/function names come from UE4SS_ObjectDump.txt (2026-12-17).
-- The game is Blueprint-only: player = /Game/Character/Mec.Mec_C
--
-- Files:  config.lua  all keys and settings (edit this; saving reloads the mod)
--         main.lua    noclip, respawn, teleport, grab, items, key binding
--         size.lua    grow / shrink        build.lua  grid building
--         menu.lua    in-game menu (Insert)
--
-- Hot reload: Ctrl+R in game, or just save a file (EnableAutoReloadingLuaMods = 1).
-- Multiplayer: things that touch other players or the server work best for the host.
local UEHelpers = require("UEHelpers")

local function Log(msg) print("[MyMods] " .. tostring(msg) .. "\n") end
Log("mod loaded")

-- config.lua (see that file for all settings)
local okCfg, Cfg = pcall(require, "config")
if not okCfg or type(Cfg) ~= "table" then
    Log("config.lua failed to load, using defaults: " .. tostring(Cfg))
    Cfg = {}
end
Cfg.keys = Cfg.keys or {}
Cfg.noclip = Cfg.noclip or { speed = 1200, fastMultiplier = 3 }
Cfg.grab = Cfg.grab or { maxRange = 4000, maxAngle = 15, minDist = 150, maxDist = 1500 }

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local State = {
    noclip = false,
    grabbed = nil,
    itemIndex = 1,
}

-- UEHelpers.GetPlayerController() runs FindAllOf("PlayerController") (a scan of every
-- object in the game) on EVERY call. Our loops called it ~250 times a second -> lag
-- spikes. Remember the controller's path and look it up by name instead (cheap);
-- only scan again when it's gone (map change, rejoin).
local pcPath = nil
local function GetPC()
    if pcPath then
        local pc = StaticFindObject(pcPath)
        if pc and pc:IsValid() then return pc end
        pcPath = nil
    end
    local pc = UEHelpers.GetPlayerController()
    if pc and pc:IsValid() then
        local full = pc:GetFullName()
        pcPath = full:match("^%S+%s+(.+)$") or full
        return pc
    end
    return nil
end

-- UEHelpers.GetWorld() also goes through the slow GetPlayerController.
local function GetWorld()
    local pc = GetPC()
    if pc then
        local ok, w = pcall(function() return pc:GetWorld() end)
        if ok and w and w:IsValid() then return w end
    end
    return UEHelpers.GetWorld()
end

local function GetPawn()
    local pc = GetPC()
    if pc and pc.Pawn and pc.Pawn:IsValid() then return pc.Pawn, pc end
    return nil, pc
end

-- Call a Blueprint function whose name may contain spaces. Logs errors instead of crashing.
local function Call(obj, fname, ...)
    local fn = obj[fname]
    if not fn or (fn.IsValid and not fn:IsValid()) then
        Log("function not found: " .. fname)
        return false
    end
    local ok, err = pcall(fn, obj, ...)
    if not ok then Log("call failed: " .. fname .. ": " .. tostring(err)) end
    return ok
end

local function Vec(x, y, z) return { X = x, Y = y, Z = z } end

-- Timers. NEVER use LoopAsync / ExecuteWithDelay: they run Lua on a separate thread
-- while the game thread also runs our Lua, which corrupted memory and crashed the game
-- three times. These run on the game thread only.
local function Every(ms, fn)
    LoopInGameThreadWithDelay(ms, function()
        local ok, err = pcall(fn)
        if not ok then Log("timer error: " .. tostring(err)) end
    end)
end
local function After(ms, fn)
    ExecuteInGameThreadWithDelay(ms, function()
        local ok, err = pcall(fn)
        if not ok then Log("delayed error: " .. tostring(err)) end
    end)
end

-- Safe object references. Keeping a UObject in a Lua variable across frames can crash the
-- game once the engine deletes it (a crash happened that way). Store the path instead and
-- look the object up again whenever it's needed.
local function Ref(obj)
    if not obj or not obj:IsValid() then return nil end
    local full = obj:GetFullName()
    return { path = full:match("^%S+%s+(.+)$") or full }
end
local function Deref(r)
    if not r then return nil end
    local o = StaticFindObject(r.path)
    if o and o:IsValid() then return o end
    return nil
end

-- Forward/right vectors from a rotator (degrees).
local function Dirs(rot)
    local p, y = math.rad(rot.Pitch), math.rad(rot.Yaw)
    local fwd = Vec(math.cos(p) * math.cos(y), math.cos(p) * math.sin(y), math.sin(p))
    local right = Vec(-math.sin(y), math.cos(y), 0)
    return fwd, right
end

-- The game's camera, not ControlRotation, decides where you look.
local function CamRot(pc)
    local ok, r = pcall(function() return pc.PlayerCameraManager:GetCameraRotation() end)
    if ok and r then return r end
    return pc.ControlRotation
end

local function KeyDown(pc, name)
    return pc:IsInputKeyDown({ KeyName = FName(name) })
end

local function Dist2(a, b)
    local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
    return dx * dx + dy * dy + dz * dz
end

---------------------------------------------------------------------------
-- Fall safety
-- DON'T RegisterHook functions of Mec_C's movement ("Touch Floor", "Fall Level", ...).
-- Mec_C is an AsyncTickPawn: its movement runs on the async physics thread, and a Lua
-- hook called from there runs concurrently with our game-thread Lua -> random crashes
-- inside UE4SS (happened twice). Instead we avoid falls: FloorSnap() puts you just above
-- the ground before physics is switched back on.
---------------------------------------------------------------------------
State.safeUntil = 0
local function Protect(seconds) State.safeUntil = math.max(State.safeUntil, os.clock() + seconds) end
local function EnsureHooks() end   -- kept so older callers still work; no hooks anymore

-- Line trace from a to b (Visibility channel); returns the hit point or nil.
local function LineTrace(a, b, ignoreActor)
    local ksl = StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local world = GetWorld()
    if not ksl or not ksl:IsValid() or not world then return nil end
    local hit = {}
    local ok, res = pcall(function()
        return ksl:LineTraceSingle(world, a, b,
            0, false, ignoreActor and { ignoreActor } or {}, 0, hit, true,
            { R = 0, G = 0, B = 0, A = 0 }, { R = 0, G = 0, B = 0, A = 0 }, 0)
    end)
    if not ok or not res then return nil end
    local p = hit.ImpactPoint or hit.Location
    if p and p.Z then return Vec(p.X, p.Y, p.Z) end
    return nil
end

-- Ground point straight below `loc`, or nil.
local function GroundBelow(loc, ignoreActor)
    return LineTrace(loc, Vec(loc.X, loc.Y, loc.Z - 100000), ignoreActor)
end

-- Move the pawn to just above the ground below it (call while physics is off).
local function FloorSnap(pawn)
    local loc = pawn:K2_GetActorLocation()
    local g = GroundBelow(loc, pawn)
    if not g then Log("floor snap: no ground found") return false end
    local drop = loc.Z - g.Z
    if drop > 150 then
        pawn:K2_SetActorLocation(Vec(loc.X, loc.Y, g.Z + 100), false, {}, true)
        Log(string.format("floor snap: lowered %.0f units", drop - 100))
    end
    return true
end

---------------------------------------------------------------------------
-- F1: noclip (physics based)
---------------------------------------------------------------------------
local NOCLIP_SPEED = Cfg.noclip.speed or 1200   -- units per second (config.lua)

local function GetBody(pawn)
    local root = pawn.RootComponent
    if root and root:IsValid() then return root end
    return nil
end

-- Mec_C is a physics pawn: sphere "Root" with capsule "Body", sphere "Head" etc. welded on.
-- Noclip turns physics simulation OFF and moves the actor by position (no sweep),
-- so nothing can block it. All primitive components ignore collision meanwhile.
State.savedCollision = nil

local function GetPrimitives(pawn)
    local list = {}
    local cls = StaticFindObject("/Script/Engine.PrimitiveComponent")
    local ok, comps = pcall(function() return pawn:K2_GetComponentsByClass(cls) end)
    if ok and comps then
        local function add(c)
            if c and c.get then c = c:get() end
            if c and c.IsValid and c:IsValid() then table.insert(list, c) end
        end
        if type(comps) == "table" then
            for _, c in ipairs(comps) do add(c) end          -- plain Lua table
        elseif comps.ForEach then
            comps:ForEach(function(_, elem) add(elem) end)   -- TArray
        else
            for i = 1, #comps do add(comps[i]) end
        end
    end
    if #list == 0 then
        local root = GetBody(pawn)
        if root then table.insert(list, root) end
    end
    return list
end

local function GhostCollision(pawn)
    if State.savedCollision then return end
    State.savedCollision = {}
    local names = {}
    for _, comp in ipairs(GetPrimitives(pawn)) do
        local saved = { comp = Ref(comp), enabled = nil }
        pcall(function() saved.enabled = comp:GetCollisionEnabled() end)
        pcall(function() comp:SetCollisionEnabled(0) end)            -- ECollisionEnabled::NoCollision
        table.insert(State.savedCollision, saved)
        table.insert(names, comp:GetFName():ToString())
    end
    Log("collision off on " .. #names .. " components: " .. table.concat(names, ", "))
end

local function RestoreCollision()
    if not State.savedCollision then return end
    for _, s in ipairs(State.savedCollision) do
        local comp = Deref(s.comp)
        if comp and s.enabled ~= nil then
            pcall(function() comp:SetCollisionEnabled(s.enabled) end)
        end
    end
    State.savedCollision = nil
    Log("collision restored")
end

local function SetNoclip(on)
    local pawn = GetPawn()
    if not pawn then Log("no pawn") return end
    EnsureHooks()
    pcall(function() pawn["Request Fly"] = on end)   -- game's own (dev) fly flag
    local body = GetBody(pawn)
    if on then
        GhostCollision(pawn)
        if body then
            pcall(function() body:SetSimulatePhysics(false) end)
            pcall(function() body:SetEnableGravity(false) end)
        end
        pawn:SetActorEnableCollision(false)
    else
        State.unfreezeChecks = 20
        local okSnap, errSnap = pcall(FloorSnap, pawn)   -- land gently instead of falling (physics still off)
        if not okSnap then Log("floor snap error: " .. tostring(errSnap)) end
        pawn:SetActorEnableCollision(true)
        RestoreCollision()
        if body then
            pcall(function() body:SetEnableGravity(true) end)
            pcall(function() body:SetSimulatePhysics(true) end)
            pcall(function() body:SetPhysicsLinearVelocity(Vec(0, 0, 0), false, FName("None")) end)
        end
        Protect(3)
    end
    if body then
        Log("simulating=" .. tostring(body:IsSimulatingPhysics(FName("None"))))
    end
    Log("noclip = " .. tostring(on))
end

local function NoclipTick()
    local pawn, pc = GetPawn()
    if not pawn or not pc then return end
    local rot = CamRot(pc)
    local fwd, right = Dirs(rot)
    local step = (State.noclipSpeed or NOCLIP_SPEED) * 0.016
    if KeyDown(pc, "LeftShift") then step = step * (Cfg.noclip.fastMultiplier or 3) end

    local d = Vec(0, 0, 0)
    local function add(v, s) d.X = d.X + v.X * s; d.Y = d.Y + v.Y * s; d.Z = d.Z + v.Z * s end
    if KeyDown(pc, "W") then add(fwd, 1) end
    if KeyDown(pc, "S") then add(fwd, -1) end
    if KeyDown(pc, "D") then add(right, 1) end
    if KeyDown(pc, "A") then add(right, -1) end
    if KeyDown(pc, "SpaceBar") then d.Z = d.Z + 1 end
    if KeyDown(pc, "LeftControl") then d.Z = d.Z - 1 end

    pcall(function() pawn["Request Fly"] = true end)
    local body = GetBody(pawn)
    -- the game may switch physics back on; keep it off
    if body and body:IsSimulatingPhysics(FName("None")) then
        pcall(function() body:SetSimulatePhysics(false) end)
    end
    if d.X == 0 and d.Y == 0 and d.Z == 0 then return end
    local loc = pawn:K2_GetActorLocation()
    -- bSweep=false: plain teleport, walls are ignored
    pawn:K2_SetActorLocation(Vec(loc.X + d.X * step, loc.Y + d.Y * step, loc.Z + d.Z * step), false, {}, true)
end

-- Watchdog: the root sphere is always physics-simulated in normal play. If noclip is off
-- but physics is still off, you are frozen in place (happened after turning noclip off).
-- Switch it back on.
-- Only for 5 s after noclip turns off, so we never fight the game's own states (dead etc.).
Every(250, function()
    if State.noclip or (State.unfreezeChecks or 0) <= 0 then return end
    State.unfreezeChecks = State.unfreezeChecks - 1
    local pawn = GetPawn()
    if not pawn then return end
    local body = GetBody(pawn)
    if not body then return end
    if body:IsSimulatingPhysics(FName("None")) then return end
    pawn:SetActorEnableCollision(true)
    RestoreCollision()
    pcall(function() body:SetCollisionEnabled(3) end)          -- QueryAndPhysics, needed to simulate
    pcall(function() body:SetEnableGravity(true) end)
    pcall(function() body:SetSimulatePhysics(true) end)
    pcall(function() pawn["Request Fly"] = false end)
    Log("unfreeze: physics was off outside noclip, turned it back on (simulating=" ..
        tostring(body:IsSimulatingPhysics(FName("None"))) .. ")")
end)

local function ToggleNoclip()
    State.noclip = not State.noclip
    SetNoclip(State.noclip)
end

Every(16, function() if State.noclip then NoclipTick() end end)

---------------------------------------------------------------------------
-- F2: respawn
---------------------------------------------------------------------------
local function Respawn()
    local pawn = GetPawn()
    if not pawn then Log("no pawn") return end
    Log("respawn: Alive=" .. tostring(pawn.Alive) .. " -> calling Mec_C 'Respawn'")
    Call(pawn, "Respawn")
end

local function TeleportToSpawn()
    local pawn = GetPawn()
    if not pawn then return end
    -- JoinSpawn_C = where players appear in the lobby (safe). PlayerSpawnTest_C put us in walls.
    local spawns = FindAllOf("JoinSpawn_C") or FindAllOf("PlayerStart")
    if not spawns or #spawns == 0 then Log("no spawn points found") return end
    local s = spawns[math.random(#spawns)]
    local loc, rot = s:K2_GetActorLocation(), s:K2_GetActorRotation()
    loc = Vec(loc.X, loc.Y, loc.Z + 50)   -- a bit above the floor
    Log("teleporting to " .. s:GetFullName())
    -- "Request TP"(Location, Orientation) is the game's own replicated teleport.
    EnsureHooks(); Protect(3)
    if not Call(pawn, "Request TP", loc, rot.Yaw) then
        pawn:K2_TeleportTo(loc, rot)
    end
end

---------------------------------------------------------------------------
-- Items: F3 previous, F6 next, F7 put selected item in your hand
---------------------------------------------------------------------------
local ITEMS = Cfg.items or { "/Game/Items/Guns/Pistol/DA_Pistol.DA_Pistol" }

local function ShortName(path) return path:match("%.([%w_]+)$") or path end

local function CycleItem()
    State.itemIndex = State.itemIndex % #ITEMS + 1
    Log("selected item: " .. ShortName(ITEMS[State.itemIndex]))
end

-- Str_ItemState { Value (ammo/charge), Time }. Blueprint struct fields have GUID suffixes.
local function ItemState()
    return { Value_8_5511228644AD6F4D6D0589BD4438C32F = 30, Time_15_AFBBFC834F820A0E18A707A477B6D3FE = 0 }
end

local function LoadItemData(path)
    local data = StaticFindObject(path)
    if not data or not data:IsValid() then pcall(LoadAsset, path); data = StaticFindObject(path) end
    if not data or not data:IsValid() then Log("item data not found: " .. path) return nil end
    return data
end

-- Flags the game's cheat functions probably check. Only the host has the GameMode.
local function EnableCheats(pawn)
    pcall(function() local gm = UEHelpers.GetGameModeBase(); if gm and gm:IsValid() then gm.Cheat = true end end)
    pcall(function() local gi = UEHelpers.GetGameInstance(); if gi and gi:IsValid() then gi["Admin Cheat"] = true end end)
    pcall(function() pawn.DebugMenu = true end)
end

local function PrevItem()
    State.itemIndex = (State.itemIndex - 2) % #ITEMS + 1
    Log("selected item: " .. ShortName(ITEMS[State.itemIndex]))
end

-- F8: spawn the selected item on the floor in front of you, as a real pickup.
-- Uses a map Item_Spawner_C ("Spawn Item"(Str_Item)), the game's own round-start spawner,
-- then moves the new WorldItem_C to us with its "All Spawn Position"(Location, Orientation).
local function WorldItemSet()
    local set = {}
    for _, w in ipairs(FindAllOf("WorldItem_C") or {}) do set[w:GetAddress()] = true end
    return set
end

local function SpawnFloorItem()
    local pawn, pc = GetPawn()
    if not pawn then Log("no pawn") return end
    local path = ITEMS[State.itemIndex]
    local data = LoadItemData(path)
    if not data then return end
    -- Clients can't use map spawners (server-only). Use our own pawn's server RPC
    -- Net Drop Item(Data, Item State, Location, Rotator, Direction, Velocity, bag) instead.
    if not pawn:HasAuthority() then
        local yawC = CamRot(pc).Yaw
        local f2 = Dirs({ Pitch = 0, Yaw = yawC, Roll = 0 })
        local l2 = pawn:K2_GetActorLocation()
        local at2 = Vec(l2.X + f2.X * 120, l2.Y + f2.Y * 120, l2.Z + 30)
        Log("floor spawn (client) " .. ShortName(path))
        Call(pawn, "Net Drop Item", data, ItemState(), at2, { Pitch = 0, Yaw = yawC, Roll = 0 }, f2, Vec(0, 0, 0), false)
        return
    end
    local spawners = FindAllOf("Item_Spawner_C")
    if not spawners or #spawners == 0 then Log("no Item_Spawner_C in this map") return end

    local yaw = CamRot(pc).Yaw
    local fwd = Dirs({ Pitch = 0, Yaw = yaw, Roll = 0 })
    local loc = pawn:K2_GetActorLocation()
    local at = Vec(loc.X + fwd.X * 120, loc.Y + fwd.Y * 120, loc.Z + 30)

    local before = WorldItemSet()
    local spawner = spawners[math.random(#spawners)]
    pcall(function() spawner.Used = false end)
    local item = {
        Data_18_5511228644AD6F4D6D0589BD4438C32F = data,
        State_19_AFBBFC834F820A0E18A707A477B6D3FE = ItemState(),
    }
    Log("floor spawn " .. ShortName(path) .. " via " .. spawner:GetFName():ToString())
    if not Call(spawner, "Spawn Item", item) then return end

    -- give the spawn a moment, then find the new item and bring it here
    After(200, function()
        do
            local found
            for _, w in ipairs(FindAllOf("WorldItem_C") or {}) do
                if not before[w:GetAddress()] then found = w break end
            end
            if not found then Log("spawner made no new WorldItem") return end
            if not Call(found, "All Spawn Position", at, yaw) then
                found:K2_SetActorLocation(at, false, {}, true)
            end
            Log("item placed: " .. found:GetFName():ToString())
        end
    end)
end

-- F5: put the selected item in your hand, visible to everyone.
-- "Set Hand Item" alone only changes your own screen. As host we also write the
-- replicated hand properties (Net Hand ItemNew = Str_Item{Data,State}, Net Hand Item,
-- Net Item State) so they reach the other players, and broadcast "All Pick Item".
local function GiveItem()
    local pawn, pc = GetPawn()
    if not pawn then Log("no pawn") return end
    local data = LoadItemData(ITEMS[State.itemIndex])
    if not data then return end
    Log("giving " .. ShortName(ITEMS[State.itemIndex]) .. " host=" .. tostring(pawn:HasAuthority()))
    EnableCheats(pawn)
    local st = ItemState()
    -- Set Hand Item(Item Data, Item State, From Bag, Interaction Aim, CD, HUD, Exhaust)
    Call(pawn, "Set Hand Item", data, st, false, Vec(0, 0, 0), false, true, false)

    local ok = pcall(function()
        pawn["Net Hand ItemNew"] = {
            Data_18_5511228644AD6F4D6D0589BD4438C32F = data,
            State_19_AFBBFC834F820A0E18A707A477B6D3FE = st,
        }
        pawn["Net Hand Item"] = data
        pawn["Net Item State"] = st
    end)
    Log("replicated hand set: " .. tostring(ok))
    -- Client path: ask the server through our own pawn's server RPCs. These are what the
    -- game itself sends when you switch items, so the server accepts them from a client.
    local item = {
        Data_18_5511228644AD6F4D6D0589BD4438C32F = data,
        State_19_AFBBFC834F820A0E18A707A477B6D3FE = st,
    }
    Call(pawn, "Net Switch Item", item)
    Call(pawn, "Net Set Item State", item)
    pcall(function() pawn["OnRep_Net Hand ItemNew"](pawn) end)
    -- multicast: play the pickup on every client
    Call(pawn, "All Pick Item", data, CamRot(pc) and Dirs(CamRot(pc)) or Vec(0, 0, 0))
end

-- Other players, rescanned twice a second (FindAllOf is a full object scan; never
-- call it every frame). Stored as paths, see Ref/Deref.
local playerRefs = {}
Every(500, function()
    local me = GetPawn()
    local list = {}
    for _, m in ipairs(FindAllOf("Mec_C") or {}) do
        if m:IsValid() and (not me or m:GetAddress() ~= me:GetAddress()) then
            table.insert(list, Ref(m))
        end
    end
    playerRefs = list
end)
local function Players()
    local out = {}
    for _, r in ipairs(playerRefs) do
        local m = Deref(r)
        if m then table.insert(out, m) end
    end
    return out
end

---------------------------------------------------------------------------
-- F4: grab the player you are looking at, fly them around with your camera.
-- Players' own clients control their position, so a server-side move gets
-- overwritten. "All TP" is a multicast that teleports them on every machine,
-- including their own. Host only.
---------------------------------------------------------------------------
local GRAB_MAX_RANGE = Cfg.grab.maxRange or 4000   -- how far away you can grab
local GRAB_MAX_ANGLE = Cfg.grab.maxAngle or 15     -- degrees off your crosshair
local GRAB_MIN_DIST, GRAB_MAX_DIST = Cfg.grab.minDist or 150, Cfg.grab.maxDist or 1500

local function CamLoc(pc, pawn)
    local ok, l = pcall(function() return pc.PlayerCameraManager:GetCameraLocation() end)
    if ok and l then return l end
    return pawn:K2_GetActorLocation()
end

local function FindLookedAtPlayer(me, pc)
    local eye = CamLoc(pc, me)
    local fwd = Dirs(CamRot(pc))
    local best, bestAngle, bestDist
    for _, m in ipairs(Players()) do
        do
            local p = m:K2_GetActorLocation()
            local v = Vec(p.X - eye.X, p.Y - eye.Y, p.Z - eye.Z)
            local dist = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
            if dist > 1 and dist < GRAB_MAX_RANGE then
                local dot = (v.X * fwd.X + v.Y * fwd.Y + v.Z * fwd.Z) / dist
                local angle = math.deg(math.acos(math.max(-1, math.min(1, dot))))
                if angle < GRAB_MAX_ANGLE and (not bestAngle or angle < bestAngle) then
                    best, bestAngle, bestDist = m, angle, dist
                end
            end
        end
    end
    return best, bestDist
end

local function GrabToggle()
    if State.grabbed then
        Log("released player")
        State.grabbed = nil
        Protect(3)
        return
    end
    local me, pc = GetPawn()
    if not me then Log("no pawn") return end
    if not me:HasAuthority() then Log("grab: you are a client; moving other players only works for the host (the mod must run on the host)") end
    local target, dist = FindLookedAtPlayer(me, pc)
    if not target then Log("no player under crosshair") return end
    State.grabbed = Ref(target)
    State.grabDist = math.max(GRAB_MIN_DIST, math.min(GRAB_MAX_DIST, dist))
    Log(string.format("grabbed %s at %.0f units host=%s", target:GetFName():ToString(), State.grabDist, tostring(me:HasAuthority())))
end

local function GrabTick()
    local g = Deref(State.grabbed)
    if not g then State.grabbed = nil return end
    local me, pc = GetPawn()
    if not me then return end
    local rot = CamRot(pc)
    local fwd = Dirs(rot)
    local eye = CamLoc(pc, me)
    local d = State.grabDist or 300
    local at = Vec(eye.X + fwd.X * d, eye.Y + fwd.Y * d, eye.Z + fwd.Z * d)
    if not Call(g, "All TP", at, rot.Yaw + 180) then
        g:K2_SetActorLocation(at, false, {}, true)
    end
end

Every(50, function() if State.grabbed then GrabTick() end end)

-- Throw (host only): release the held player with a velocity along your view and fly
-- them along a ballistic arc with "All TP" steps until they hit something.
local THROW_SPEED = (Cfg.grab and Cfg.grab.throwSpeed) or 2500
local GRAVITY = 980
local function ThrowGrabbed()
    local g = Deref(State.grabbed)
    if not g then Log("throw: not holding anyone (grab with F4 first)") return end
    local _, pc = GetPawn()
    local fwd = Dirs(CamRot(pc))
    State.grabbed = nil
    State.throw = {
        ref = Ref(g),
        pos = g:K2_GetActorLocation(),
        vel = Vec(fwd.X * THROW_SPEED, fwd.Y * THROW_SPEED, fwd.Z * THROW_SPEED + 300),
        steps = 0,
    }
    Log("threw " .. g:GetFName():ToString())
end

local function ThrowTick()
    local t = State.throw
    local g = Deref(t.ref)
    t.steps = t.steps + 1
    if not g or t.steps > 80 then State.throw = nil return end      -- max 4 s
    local dt = 0.05
    local p, v = t.pos, t.vel
    local nextPos = Vec(p.X + v.X * dt, p.Y + v.Y * dt, p.Z + v.Z * dt)
    v.Z = v.Z - GRAVITY * dt
    local hit = LineTrace(p, nextPos, g)
    if hit then
        -- stop just in front of whatever we hit
        local land = Vec(hit.X - v.X * 0.02, hit.Y - v.Y * 0.02, hit.Z + 60)
        if not Call(g, "All TP", land, 0) then g:K2_SetActorLocation(land, false, {}, true) end
        State.throw = nil
        return
    end
    t.pos = nextPos
    if not Call(g, "All TP", nextPos, 0) then g:K2_SetActorLocation(nextPos, false, {}, true) end
end

Every(50, function() if State.throw then ThrowTick() end end)
---------------------------------------------------------------------------
-- Shared API for the other modules (size.lua, build.lua, menu.lua)
---------------------------------------------------------------------------

MM = {
    Log = Log, GetWorld = GetWorld, Players = Players, GroundBelow = GroundBelow, LineTrace = LineTrace, Cfg = Cfg, State = State, UEHelpers = UEHelpers,
    Every = Every, After = After,
    GetPC = GetPC, GetPawn = GetPawn, Call = Call, Vec = Vec, Dirs = Dirs, Ref = Ref, Deref = Deref,
    CamRot = CamRot, CamLoc = CamLoc, KeyDown = KeyDown, Protect = Protect,
    EnsureHooks = EnsureHooks, ITEMS = ITEMS, ShortName = ShortName,
    actions = {
        noclip = ToggleNoclip, respawn = Respawn, teleport = TeleportToSpawn,
        grab = GrabToggle, throw = ThrowGrabbed, giveItem = GiveItem, prevItem = PrevItem, loadItemData = LoadItemData,
        nextItem = CycleItem, floorItem = SpawnFloorItem,
    },
}
function MM.SetNoclipSpeed(v) State.noclipSpeed = v end
function MM.NoclipSpeed() return State.noclipSpeed or NOCLIP_SPEED end

-- Each module adds its own actions to MM.actions.
for _, mod in ipairs({ "size", "build", "god", "aimbot", "protect", "fish", "menu" }) do
    local ok, err = pcall(require, mod)
    if ok then Log("module loaded: " .. mod) else Log("module FAILED: " .. mod .. ": " .. tostring(err)) end
end

---------------------------------------------------------------------------
-- Key binds from config.lua ("F1", "CONTROL+X", ...)
---------------------------------------------------------------------------
local function ParseKey(spec)
    if not spec or spec == "" then return nil end
    local mods, keyName = {}, nil
    for part in string.gmatch(spec, "[^+]+") do
        part = part:upper():gsub("%s", "")
        local ALIAS = { INSERT = "INS", DELETE = "DEL", ENTER = "RETURN", CTRL = "CONTROL", ESC = "ESCAPE" }
        part = ALIAS[part] or part
        if ModifierKey[part] then table.insert(mods, ModifierKey[part]) else keyName = part end
    end
    if not keyName or not Key[keyName] then return nil end
    return Key[keyName], mods
end

local bound = {}
for action, spec in pairs(Cfg.keys) do
    local fn = MM.actions[action]
    local key, mods = ParseKey(spec)
    if fn and key then
        -- build the game-thread function once; the key callback only queues it
        local inner = function()
            local ok, err = pcall(fn)
            if not ok then Log("action " .. action .. " failed: " .. tostring(err)) end
        end
        local run = function() ExecuteInGameThread(inner) end
        if #mods > 0 then RegisterKeyBind(key, mods, run) else RegisterKeyBind(key, run) end
        table.insert(bound, action .. "=" .. spec)
    elseif spec ~= "" then
        Log("cannot bind " .. action .. " = '" .. tostring(spec) .. "'" .. (fn and " (bad key name)" or " (no such action)"))
    end
end
table.sort(bound)
Log("key binds: " .. table.concat(bound, " | "))