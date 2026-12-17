# MyMods – UE4SS Lua mod for LOCKDOWN Protocol

Noclip, size change, Fortnite-style building, items, god mode, aimbot and an in-game menu
for LOCKDOWN Protocol (Unreal Engine 5.5), made with [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) v4.0.0.
For private lobbies with friends.

## Install

Full step-by-step guide: [SETUP.md](SETUP.md). Notes for AI coding agents: [AGENTS.md](AGENTS.md).


1. Install UE4SS v4.0.0 into
   `...\LOCKDOWN Protocol\LockdownProtocol\Binaries\Win64\` (`dwmapi.dll` + `ue4ss\`).
2. Add `MyMods : 1` to `ue4ss\Mods\mods.txt` (above the `Keybinds` line).
3. Run `link.cmd`. It links `MyMods\` from this repo into `ue4ss\Mods\MyMods`,
   so edits here go live in the game.
4. Optional, for hot reload: in `ue4ss\UE4SS-settings.ini` set
   `EnableHotReloadSystem = 1` and `EnableAutoReloadingLuaMods = 1`.

## Files

| File | What it does |
|---|---|
| `MyMods/Scripts/config.lua` | All keys and settings – edit this |
| `MyMods/Scripts/main.lua` | Core: noclip, respawn, teleport, grab, items, key binding |
| `MyMods/Scripts/size.lua` | Grow / shrink |
| `MyMods/Scripts/build.lua` | Grid building |
| `MyMods/Scripts/god.lua` | God mode |
| `MyMods/Scripts/aimbot.lua` | Aimbot + rifle toggle |
| `MyMods/Scripts/protect.lua` | Anti-grab / anti-throw protection |
| `MyMods/Scripts/fish.lua` | Fish-slap the player you look at (client-side) |
| `MyMods/Scripts/menu.lua` | In-game menu (3D text) |

## Default keys

| Key | Action |
|---|---|
| F1 | Noclip (WASD, Space up, Ctrl down, Shift fast) |
| F2 | Respawn |
| F3 | Teleport to a lobby spawn |
| F4 | Grab / release the player you look at (host only) |
| F5 | Put selected item in hand |
| F6 / F7 | Previous / next item |
| F8 | Drop selected item on the floor |
| F9 | God mode |
| K | Aimbot + rifle (hold right mouse to aim) |
| L | Anti-grab protection on/off (on by default) |
| V | Throw the player you hold (host only) |
| C | Fish-slap the player under your crosshair (works as a client) |
| PgUp / PgDn / Home | Bigger / smaller / normal size |
| B | Build mode on/off |
| G / Z / R | Place / next piece / rotate |
| X / Ctrl+X | Undo / remove all builds |
| Ins | Menu (arrows + Enter) |

Change any of them in `config.lua`. With hot reload on, saving a file reloads the mod;
otherwise press Ctrl+R in game.

## Notes

- Log: `...\Win64\ue4ss\UE4SS.log`, lines start with `[MyMods]`.
- Game class/function names come from the UE4SS object dump (the player is `/Game/Character/Mec.Mec_C`).
- As a client: noclip, size, building, teleport and items-in-hand work for you; grabbing
  players and anything the server decides needs the host to run the mod. Builds are only
  visible to you.
