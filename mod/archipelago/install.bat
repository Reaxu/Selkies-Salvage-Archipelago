@echo off
rem Installs the Archipelago mod: tells the game to load ap_bridge.gd at startup.
set "D=%~dp0"
set "D=%D:\=/%"
(
echo [autoload]
echo.
echo Archipelago="*%D%ap_bridge.gd"
) > "%~dp0..\override.cfg"
echo Installed. Start the game and press F8 to connect.
pause
