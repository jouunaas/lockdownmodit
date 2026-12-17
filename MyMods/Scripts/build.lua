-- build.lua: Fortnite-style building on a grid.
--   B toggle build mode (shows a see-through preview), Z next piece, R rotate,
--   G place, X undo, Ctrl+X remove everything you built.  (keys in config.lua)
--
-- Pieces are StaticMeshActors with the engine's basic shapes, spawned on YOUR machine.
-- Your own movement is simulated on your machine, so you can walk/climb on them,
-- but other players don't see them (they'll see you standing on air).
local MM = MM
local Log, Vec, Dirs = MM.Log, MM.Vec, MM.Dirs
local cfg = MM.Cfg.build or {}
local GRID = cfg.grid or 400
local DIST = cfg.distance or 500
local MAX = cfg.maxPieces or 300
local PIECES = cfg.pieces or {
    { name = "Floor", mesh = "Cube", scale = { 4, 4, 0.2 }, kind = "floor" },
    { name = "Wall",  mesh = "Cube", scale = { 0.2, 4, 4 }, kind = "wall" },
    { name = "Ramp",  mesh = "Cube", scale = { 5.66, 4, 0.2 }, kind = "ramp" },
}

local B = {
    on = false,
    piece = 1,
    rot = 0,          -- extra yaw in 90 degree steps
    placed = {},      -- list of actors we built, oldest first
    ghost = nil,
    ghostPiece = nil,
}

local MESH_PREFIX = "/Engine/BasicShapes/"
-- Marker stored in a harmless render property so we only ever touch our own actors
-- (checking mesh + mobility wrongly matched 16 map objects).
local TAG_PIECE, TAG_GHOST = 7331, 7332
local function MeshPath(name) return MESH_PREFIX .. name .. "." .. name end

local function Find(path)
    local o = StaticFindObject(path)
    if not o or not o:IsValid() then pcall(LoadAsset, path); o = StaticFindObject(path) end
    if o and o:IsValid() then return o end
    Log("build: asset not found " .. path)
    return nil
end

---------------------------------------------------------------------------
-- Spawning
---------------------------------------------------------------------------
local function SpawnPiece(piece, loc, rot, ghost)
    local world = MM.UEHelpers.GetWorld()
    local cls = Find("/Script/Engine.StaticMeshActor")
    local mesh = Find(MeshPath(piece.mesh))
    if not world or not cls or not mesh then return nil end

    local actor = world:SpawnActor(cls, loc, rot)
    if not actor or not actor:IsValid() then Log("build: SpawnActor failed") return nil end
    local comp = actor.StaticMeshComponent
    pcall(function() comp:SetMobility(2) end)                 -- Movable
    pcall(function() comp:SetTranslucentSortPriority(ghost and TAG_GHOST or TAG_PIECE) end)
    comp:SetStaticMesh(mesh)
    local mat = Find(ghost and (cfg.ghostMaterial or "/Engine/EngineMaterials/WorldGridMaterial.WorldGridMaterial")
                         or (cfg.material or "/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"))
    if mat then pcall(function() comp:SetMaterial(0, mat) end) end
    local s = piece.scale or { 1, 1, 1 }
    actor:SetActorScale3D(Vec(s[1], s[2], s[3]))
    if ghost then
        pcall(function() comp:SetCollisionEnabled(0) end)     -- NoCollision
        actor:SetActorEnableCollision(false)
        pcall(function() comp:SetCastShadow(false) end)
    end
    return actor
end

local function Destroy(actor)
    if actor and actor:IsValid() then pcall(function() actor:K2_DestroyActor() end) end
end

---------------------------------------------------------------------------
-- Grid placement
---------------------------------------------------------------------------
local function Placement(piece)
    local pawn, pc = MM.GetPawn()
    if not pawn then return nil end
    local camRot = MM.CamRot(pc)
    local eye = MM.CamLoc(pc, pawn)
    local fwd = Dirs(camRot)
    local t = Vec(eye.X + fwd.X * DIST, eye.Y + fwd.Y * DIST, eye.Z + fwd.Z * DIST)

    local cx = math.floor(t.X / GRID) * GRID + GRID / 2
    local cy = math.floor(t.Y / GRID) * GRID + GRID / 2
    local cz = math.floor(t.Z / GRID) * GRID                       -- cell bottom
    local yaw = math.floor((camRot.Yaw + B.rot * 90) / 90 + 0.5) * 90

    if piece.kind == "floor" then
        return Vec(cx, cy, cz), { Pitch = 0, Yaw = yaw, Roll = 0 }
    elseif piece.kind == "wall" then
        local r = math.rad(yaw)
        return Vec(cx + math.cos(r) * GRID / 2, cy + math.sin(r) * GRID / 2, cz + GRID / 2),
               { Pitch = 0, Yaw = yaw, Roll = 0 }
    elseif piece.kind == "ramp" then
        return Vec(cx, cy, cz + GRID / 2), { Pitch = 45, Yaw = yaw, Roll = 0 }
    else -- block
        return Vec(cx, cy, cz + GRID / 2), { Pitch = 0, Yaw = yaw, Roll = 0 }
    end
end

---------------------------------------------------------------------------
-- Preview (ghost)
---------------------------------------------------------------------------
-- B.ghost and B.placed hold MM.Ref() paths, never raw objects (stale objects crash the game).
local function RemoveGhost()
    Destroy(MM.Deref(B.ghost))
    B.ghost, B.ghostPiece = nil, nil
end

local function UpdateGhost()
    if not B.on then return end
    local piece = PIECES[B.piece]
    local loc, rot = Placement(piece)
    if not loc then return end
    local g = MM.Deref(B.ghost)
    if not g or B.ghostPiece ~= B.piece then
        RemoveGhost()
        g = SpawnPiece(piece, loc, rot, true)
        B.ghost = MM.Ref(g)
        B.ghostPiece = B.piece
    end
    if g then
        g:K2_SetActorLocationAndRotation(loc, rot, false, {}, true)
    end
end

LoopAsync(33, function()
    if B.on then ExecuteInGameThread(function() pcall(UpdateGhost) end) end
    return false
end)

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
local function Toggle()
    B.on = not B.on
    if not B.on then RemoveGhost() end
    Log("build mode = " .. tostring(B.on) .. " (piece: " .. PIECES[B.piece].name .. ")")
end

local function NextPiece()
    if not B.on then return end
    B.piece = B.piece % #PIECES + 1
    Log("build piece: " .. PIECES[B.piece].name)
end

local function Rotate()
    if not B.on then return end
    B.rot = (B.rot + 1) % 4
end

local function Place()
    if not B.on then return end
    local piece = PIECES[B.piece]
    local loc, rot = Placement(piece)
    if not loc then return end
    local a = SpawnPiece(piece, loc, rot, false)
    if not a then return end
    table.insert(B.placed, MM.Ref(a))
    while #B.placed > MAX do Destroy(MM.Deref(table.remove(B.placed, 1))) end
    Log(string.format("placed %s (%d total)", piece.name, #B.placed))
end

local function Undo()
    if not B.on then return end
    Destroy(MM.Deref(table.remove(B.placed)))
    Log("undo (" .. #B.placed .. " left)")
end

local function ClearAll()
    for _, r in ipairs(B.placed) do Destroy(MM.Deref(r)) end
    B.placed = {}
    Log("all built pieces removed")
end

MM.actions.buildMode     = Toggle
MM.actions.buildPiece    = NextPiece
MM.actions.buildRotate   = Rotate
MM.actions.buildPlace    = Place
MM.actions.buildUndo     = Undo
MM.actions.buildClearAll = ClearAll

MM.Build = {
    IsOn = function() return B.on end,
    Toggle = Toggle,
    PieceName = function() return PIECES[B.piece].name end,
    StepPiece = function(dir) B.piece = (B.piece - 1 + dir) % #PIECES + 1 end,
    Count = function() return #B.placed end,
    ClearAll = ClearAll,
}

---------------------------------------------------------------------------------------------------------------------------------------------
-- After a hot reload: adopt pieces from the previous run, remove its ghost.
-- Only actors carrying our marker (TranslucencySortPriority 7331/7332) are touched.
---------------------------------------------------------------------------
ExecuteInGameThread(function()
    local adopted, ghosts = 0, 0
    for _, a in ipairs(FindAllOf("StaticMeshActor") or {}) do
        pcall(function()
            local tag = a.StaticMeshComponent.TranslucencySortPriority
            if tag == TAG_PIECE then
                table.insert(B.placed, MM.Ref(a)); adopted = adopted + 1
            elseif tag == TAG_GHOST then
                Destroy(a); ghosts = ghosts + 1
            end
        end)
    end
    if adopted + ghosts > 0 then Log("build: kept " .. adopted .. " pieces, removed " .. ghosts .. " old previews") end
end)