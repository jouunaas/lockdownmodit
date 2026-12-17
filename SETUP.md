# Setup

Step-by-step install for a new PC, from a clean Steam install of LOCKDOWN Protocol.

## 1. Find the game folder

Steam → right-click LOCKDOWN Protocol → Manage → Browse local files. The folder we need is

```
<Steam library>\steamapps\common\LOCKDOWN Protocol\LockdownProtocol\Binaries\Win64\
```

It contains `LockdownProtocol-Win64-Shipping.exe`. Everything below happens in this `Win64` folder.

The game is Unreal Engine 5.5 and ships without EasyAntiCheat or BattlEye.

## 2. Install UE4SS

1. Download **UE4SS v4.0.0** from the official releases page:
   https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0
   File: `UE4SS_v4.0.0.zip` (8,758,673 bytes). Don't use the `zDEV-` or experimental builds.
2. Extract it into `Win64\`. You should now have:
   ```
   Win64\dwmapi.dll
   Win64\ue4ss\UE4SS.dll
   Win64\ue4ss\UE4SS-settings.ini
   Win64\ue4ss\Mods\...
   ```
   No game file is overwritten.

To uninstall later, delete `dwmapi.dll` and the `ue4ss` folder.

## 3. Configure UE4SS

Edit `Win64\ue4ss\UE4SS-settings.ini` (keep a copy of the original):

| Setting | Value | Why |
|---|---|---|
| `ConsoleEnabled` | `0` | keep off: the window steals input focus |
| `GuiConsoleEnabled` | `0` | keep off for play (turn on only to use the GUI dumpers) |
| `GuiConsoleVisible` | `0` | |
| `EnableHotReloadSystem` | `1` | Ctrl+R reloads mods in game |
| `EnableAutoReloadingLuaMods` | `1` | saving a mod file reloads it |

If the game crashes on start or the GUI is broken, change `GraphicsAPI = opengl` to `dx11`.

## 4. Enable the mod

Add this line to `Win64\ue4ss\Mods\mods.txt`, **above** the `Keybinds : 1` line:

```
MyMods : 1
```

## 5. Link the repo into the game

Clone this repo anywhere, then run `link.cmd` from it. It creates a directory junction

```
Win64\ue4ss\Mods\MyMods  ->  <repo>\MyMods
```

so the game loads the mod straight from the repo. If your Steam library isn't in
`C:\Program Files (x86)\Steam`, edit the `GAME=` line in `link.cmd` first.

No junction wanted? Copy `MyMods\` into `Win64\ue4ss\Mods\` instead (then copy again after every change).

## 6. First launch

Start the game from Steam as usual. A UE4SS window opens next to the game. Check
`Win64\ue4ss\UE4SS.log` for:

```
[MyMods] mod loaded
[MyMods] module loaded: size / build / god / aimbot / menu
[MyMods] key binds: ...
```

`module FAILED` or `cannot bind` lines mean something needs fixing. Keys are listed in
the README and set in `MyMods\Scripts\config.lua`.

## 7. Object dump (for finding game names)

Only needed when writing new features. Load into a lobby, then press **Ctrl+J**.
UE4SS writes `Win64\ue4ss\UE4SS_ObjectDump.txt` (~40 MB) with every loaded class,
function, property and parameter.

Avoid **Ctrl+Numpad 8** (static mesh dump): it crashed the game.

## After a game update or "Verify integrity of game files"

Steam may remove `dwmapi.dll`, the `ue4ss` folder or the link. Redo steps 2–5.
UE4SS can also break after a game update until a new UE4SS version comes out.
