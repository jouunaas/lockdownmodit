@echo off
rem Links this repo's MyMods folder into the game's UE4SS Mods folder (directory junction).
rem Run again if Steam removed the link (e.g. after "Verify integrity of game files").
rem Needs UE4SS installed and "MyMods : 1" in ue4ss\Mods\mods.txt.

set "GAME=C:\Program Files (x86)\Steam\steamapps\common\LOCKDOWN Protocol\LockdownProtocol\Binaries\Win64\ue4ss\Mods"
set "SRC=%~dp0MyMods"

if not exist "%GAME%" (
    echo UE4SS Mods folder not found: "%GAME%"
    echo Install UE4SS first or edit GAME in this file.
    exit /b 1
)
if exist "%GAME%\MyMods" (
    echo "%GAME%\MyMods" already exists - not touching it.
    echo If it is an old copy, move it away first, then run this again.
    exit /b 1
)
mklink /J "%GAME%\MyMods" "%SRC%"
