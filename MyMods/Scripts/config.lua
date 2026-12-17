-- MyMods configuration. Edit, save, and the mod reloads by itself
-- (EnableAutoReloadingLuaMods), or press Ctrl+R in game.
--
-- Key names: anything from ue4ss\Mods\Keybinds\Scripts\main.lua, e.g. "F1", "B", "G",
-- "PAGE_UP", "HOME", "INS", "UP_ARROW", "RETURN", "DEL", "NUM_ONE".
-- Add a modifier with "+": "CONTROL+B", "SHIFT+F1", "ALT+G".
-- Set a key to "" to disable that action.

return {
    keys = {
        -- basics
        noclip        = "F1",
        respawn       = "F2",
        teleport      = "F3",
        grab          = "F4",
        giveItem      = "F5",
        prevItem      = "F6",
        nextItem      = "F7",
        floorItem     = "F8",

        -- size
        sizeUp        = "PAGE_UP",
        sizeDown      = "PAGE_DOWN",
        sizeReset     = "HOME",

        -- building (piece/rotate/place/undo only work while build mode is on)
        buildMode     = "B",
        buildPiece    = "Z",       -- next piece
        buildRotate   = "R",
        buildPlace    = "G",
        buildUndo     = "X",
        buildClearAll = "CONTROL+X",

        -- combat
        godMode       = "F9",
        aimbot        = "K",
        antiGrab      = "L",       -- protection from being grabbed/thrown (on by default)
        throw         = "V",       -- throw the player you hold with grab (host only)       -- on: rifle + aim assist, off: removes rifle (F11 = fullscreen toggle)
        fishSlap      = "C",       -- slap the player under your crosshair with a fish (works as a client)

        -- menu
        menu          = "INS",
        menuUp        = "UP_ARROW",
        menuDown      = "DOWN_ARROW",
        menuLeft      = "LEFT_ARROW",
        menuRight     = "RIGHT_ARROW",
        menuSelect    = "RETURN",
    },

    noclip = {
        speed = 1200,          -- units per second
        fastMultiplier = 3,    -- while holding Shift
    },

    size = {
        steps = { 0.1, 0.2, 0.5, 1, 2, 3 },
        default = 1,
    },

    build = {
        grid = 400,            -- cell size in units (100 units = 1 m)
        distance = 500,        -- how far in front of you the piece is placed
        maxPieces = 300,       -- oldest piece is removed when you go over this
        material = "/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial",
        ghostMaterial = "/Engine/EngineMaterials/WorldGridMaterial.WorldGridMaterial",
        -- Pieces are made from the engine's basic shapes (1 unit of scale = 100 game units).
        -- mesh: Cube / Cylinder / Sphere / Plane
        -- scale: X (depth) Y (width) Z (height) in units of 100
        -- kind: floor (sits on the cell bottom), wall (on the cell edge you face),
        --       ramp (45 degrees up the way you face), block (centered in the cell)
        pieces = {
            { name = "Floor",  mesh = "Cube",     scale = { 4, 4, 0.2 },   kind = "floor" },
            { name = "Wall",   mesh = "Cube",     scale = { 0.2, 4, 4 },   kind = "wall"  },
            { name = "Ramp",   mesh = "Cube",     scale = { 5.66, 4, 0.2 }, kind = "ramp" },
            { name = "Block",  mesh = "Cube",     scale = { 4, 4, 4 },     kind = "block" },
            { name = "Pillar", mesh = "Cylinder", scale = { 1, 1, 4 },     kind = "block" },
            { name = "Ball",   mesh = "Sphere",   scale = { 3, 3, 3 },     kind = "block" },
        },
    },

    aimbot = {
        fov = 30,              -- only players within this many degrees of your crosshair
        range = 6000,          -- max distance (units)
        headOffset = 60,       -- aim this far above a player's center
        smooth = 0.5,          -- 0..1, 1 = instant snap
        holdKey = "RightMouseButton",   -- UE key name to hold while aiming; "" = always
        weapon = "/Game/Items/Guns/Rifle/DA_Rifle.DA_Rifle",
    },

    protect = {
        enabled = true,             -- anti-grab on when the game starts
        burstCount = 3,             -- this many teleports ...
        burstWindow = 1.0,          -- ... within this many seconds = someone is grabbing you
        fastBurstCount = 2,         -- OR this many teleports ...
        fastBurstWindow = 0.4,      -- ... within this short a window = grab (reacts quicker)
        holdSeconds = 1.5,          -- stay pinned this long after a grab
        maxHorizontalSpeed = 2500,  -- faster than this (thrown) gets slowed down
        maxUpSpeed = 1500,
    },

    grab = {
        throwSpeed = 2500,          -- throw (V) launch speed
        maxRange = 4000,
        maxAngle = 15,
        minDist = 150,
        maxDist = 1500,
    },

    fish = {
        fishId = 0,            -- which fish (int) to send; try 1,2,... if 0 does nothing
        maxRange = 4000,       -- how far the target can be
        maxAngle = 20,         -- degrees off your crosshair
    },

    menu = {
        distance = 80,         -- how far in front of the camera the menu floats
        textSize = 3.2,
    },

    -- Items for F5/F6/F7/F8 and the menu. Full list of 48 in UE4SS_ObjectDump.txt (DA_*).
    items = {
        "/Game/Items/Guns/Pistol/DA_Pistol.DA_Pistol",
        "/Game/Items/Guns/Revolver/DA_Revolver.DA_Revolver",
        "/Game/Items/Guns/SMG/DA_SMG.DA_SMG",
        "/Game/Items/Guns/Rifle/DA_Rifle.DA_Rifle",
        "/Game/Items/Guns/Shotgun/DA_Shotgun.DA_Shotgun",
        "/Game/Items/Guns/Shorty/DA_Shorty.DA_Shorty",
        "/Game/Items/Melee/Knife/DA_Knife.DA_Knife",
        "/Game/Items/Grenade/Item/DA_Grenade.DA_Grenade",
        "/Game/Items/Melee/C4/DA_C4.DA_C4",
        "/Game/Items/Special/Detonator/DA_Detonator.DA_Detonator",
        "/Game/Items/Melee/Rez/DA_Rez.DA_Rez",
        "/Game/Items/Melee/Battery/DA_Battery.DA_Battery",
        "/Game/Items/Melee/Fuze/DA_Fuse.DA_Fuse",
        "/Game/Items/Melee/AccessCard/DA_AccessCard.DA_AccessCard",
        "/Game/Items/Melee/ScrewDriver/DA_ScrewDriver.DA_ScrewDriver",
        "/Game/Items/Melee/Fish/DA_Fish.DA_Fish",
        "/Game/Items/FieldItems/Mug/DA_Mug.DA_Mug",
    },
}
