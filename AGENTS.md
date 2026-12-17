# Instructions for coding agents

UE4SS v4.0.0 Lua mod for **LOCKDOWN Protocol** (Unreal Engine 5.5, Blueprint-only game,
co-op/social-deduction, no anti-cheat). Played in private lobbies with friends.
Read `README.md` (features, keys) and `SETUP.md` (install) first.

## Layout

```
MyMods/Scripts/main.lua     core: helpers, noclip, respawn, teleport, grab, items,
                            builds the shared MM table, loads modules, binds keys
MyMods/Scripts/config.lua   all keys and settings (returns a table)
MyMods/Scripts/size.lua     grow/shrink           build.lua  grid building
MyMods/Scripts/god.lua      god mode              aimbot.lua aimbot + rifle toggle
MyMods/Scripts/menu.lua     in-game menu (TextRenderActors)
link.cmd                    junction <game>\...\ue4ss\Mods\MyMods -> repo\MyMods
```

Game install (default): `C:\Program Files (x86)\Steam\steamapps\common\LOCKDOWN Protocol\LockdownProtocol\Binaries\Win64\`.
Log: `<Win64>\ue4ss\UE4SS.log`. Object dump: `<Win64>\ue4ss\UE4SS_ObjectDump.txt`.
The mod folder in the game is a junction to this repo, so saving a file here changes the live game
(auto-reload is on when the user has the game running).

## How modules work

- `main.lua` creates the global `MM` with shared helpers: `Log`, `Cfg`, `State`, `GetPawn`, `GetPC`,
  `Call`, `Vec`, `Dirs`, `CamRot`, `CamLoc`, `KeyDown`, `Protect`, `Ref`, `Deref`, `ITEMS`, `ShortName`,
  and `MM.actions` (name → function).
- Each module is loaded with `require` from the list in `main.lua` and registers its actions in
  `MM.actions` and an API table (`MM.Size`, `MM.Build`, `MM.God`, `MM.Aimbot`).
- Key binding is data-driven: `config.lua` `keys.<action> = "F1"` / `"CONTROL+X"` binds
  `MM.actions.<action>`. A new feature = new action + new key in `config.lua` + (optional) menu row in `menu.lua`.
- Key names are UE4SS `Key.*` names (see `<Win64>\ue4ss\Mods\Keybinds\Scripts\main.lua`), e.g. `INS` not `INSERT`.
  `KeyDown(pc, name)` takes **Unreal** key names instead (`"LeftShift"`, `"SpaceBar"`, `"RightMouseButton"`).

## Game facts (learned the hard way)

- Player = `/Game/Character/Mec.Mec_C`. It derives from `AsyncTickPawn`, a **physics pawn**, not
  `ACharacter`: no `CharacterMovement`. Root is a physics-simulated `SphereComponent`; `Head Collider`,
  `Body Collider` etc. are welded on. Noclip works by turning physics simulation off and moving with
  `K2_SetActorLocation(..., bSweep=false)`.
- The view direction comes from `PlayerCameraManager:GetCameraRotation()`; `ControlRotation` does NOT follow the mouse.
- Blueprint functions/properties have spaces: call with `obj["Net Request TP"](obj, ...)` or `MM.Call(obj, "Net Request TP", ...)`.
- Blueprint struct fields have GUID suffixes, e.g. `Str_Item { Data_18_5511228644AD6F4D6D0589BD4438C32F, State_19_AFBBFC834F820A0E18A707A477B6D3FE }`,
  `Str_ItemState { Value_8_5511228644AD6F4D6D0589BD4438C32F, Time_15_AFBBFC834F820A0E18A707A477B6D3FE }`.
- Naming convention in the game's Blueprints: `Net X` = server RPC, `All X` = multicast, `Request X` = local → server.
- Players' own clients own their position. Moving another player only works from the host via the
  multicast `All TP(Location, Orientation)`. A client can't affect other pawns at all.
- Damage is sent by the attacker: `Net Deal Damage(Victim, Health, Stamina, ...)`. Fall damage:
  `Touch Floor(Velocity)` → `Fall Level(Velocity)`.
- **Do not `RegisterHook` Mec_C functions** (movement, landing, damage). Its movement runs on the async
  physics thread; a Lua hook called from there runs concurrently with game-thread Lua and crashed the game
  twice (access violation inside UE4SS, at random times). Avoid the situation instead (e.g. `FloorSnap` in
  `main.lua` lowers you to the ground before physics turns back on; god mode tops up `Health`/`Stamina` in a loop).
- `Set Hand Item` is local only; `Net Switch Item(Str_Item)` is the server path.
- `Net Cheat DebugSpawn` kills the player – don't use it. `PlayerSpawnTest_C` spawn points are inside walls; use `JoinSpawn_C`.
- Engine basic shapes (`/Engine/BasicShapes/Cube|Cylinder|Sphere|Plane`), `TextRenderActor` and Roboto fonts are cooked and usable.

## Rules for writing code here

- **Never keep a UObject in a Lua variable across frames.** Use `MM.Ref(obj)` and `MM.Deref(ref)` (lookup by
  path). Holding a stale object crashed the game (access violation inside UE4SS).
- Touch only actors we created. Mark them (`SetTranslucentSortPriority` with a unique number: build pieces 7331,
  build ghost 7332, menu text 7333) and match on that mark. Matching by mesh/class grabbed 16 map objects once.
- Wrap engine calls in `pcall`; log failures with `Log(...)` (prefix `[MyMods]`).
- **Timers: only `MM.Every(ms, fn)` and `MM.After(ms, fn)`** (game-thread `LoopInGameThreadWithDelay` /
  `ExecuteInGameThreadWithDelay`). Never `LoopAsync` or `ExecuteWithDelay`: they run Lua on another thread at the
  same time as game-thread Lua and crashed the game repeatedly.
- Don't bind F11 (Unreal's fullscreen toggle) or F10 / `~` (console keys).
- Keep UE4SS's `ConsoleEnabled` / `GuiConsoleEnabled` off for normal play: their windows take input focus
  (the player had to press Esc after spawning).
- Modules must survive hot reload: on load, clean up or adopt leftovers from the previous run (see `build.lua`, `menu.lua`).
- Don't modify game files (exe, paks) or Steam files. UE4SS files (`UE4SS-settings.ini`, `mods.txt`) live in the
  game folder, not in this repo – tell the user if they need changing.
- There's no Lua interpreter on the dev PC; you can't run or syntax-check the code. Read your diff carefully
  (UE4SS uses Lua 5.4). The only real test is the user launching the game.
- Before calling a game function you haven't used, confirm its name and parameters in `UE4SS_ObjectDump.txt`
  (lines like `Function /Game/Character/Mec.Mec_C:Respawn` and `...Property /Game/Character/Mec.Mec_C:<Func>:<Param>`).

## Testing loop

1. User runs the game (hosting or as a client – features differ, log shows `host=true/false`).
2. User tries the keys and reports what happened.
3. Read the `[MyMods]` lines and `error`/`attempt to` lines at the end of `UE4SS.log`. For crashes, check
   `%LOCALAPPDATA%\LockdownProtocol\Saved\Crashes\*\CrashContext.runtime-xml`.
4. Fix, save (auto-reload), repeat. Commit working states.

## Conventions

- Lua: 4-space indent, `local` everything except the shared `MM` table, comments explain *why*.
- New settings go into `config.lua` with a short comment; code must have defaults if a setting is missing.
- Keep `README.md` key table in sync with `config.lua` defaults.
