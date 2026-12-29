@echo off
setlocal
set "pixelGodot=%GODOT_BIN%"
for %%G in (godot4.exe godot.exe Godot_v4.7.2-stable_win64.exe) do if not defined pixelGodot set "pixelGodot=%%~$PATH:G"
if not defined pixelGodot set "pixelGodot=%~d0\Godot_v4.7.2-stable_win64.exe"
if not exist "%pixelGodot%" (
  echo Open project.godot with Godot 4.7.2 or set GODOT_BIN to the editor executable.
  pause
  exit /b 1
)
rem The global theme needs the font before the editor's initial import pass.
set "cache=%~dp0.godot"
set "warmup=%cache%\font-import"
if not exist "%cache%\imported\unifont-*.fontdata" (
  if not exist "%warmup%\assets\font\unifont" mkdir "%warmup%\assets\font\unifont"
  >"%warmup%\project.godot" echo config_version=5
  copy /y "%~dp0assets\font\unifont\*.otf*" "%warmup%\assets\font\unifont\" >nul || exit /b 1
  start "" /wait /b "%pixelGodot%" --headless --audio-driver Dummy --path "%warmup%" --editor --import --quit --log-file "%cache%\font-import.log"
  if errorlevel 1 exit /b 1
  if not exist "%cache%\imported" mkdir "%cache%\imported"
  copy /y "%warmup%\.godot\imported\unifont-*" "%cache%\imported\" >nul || exit /b 1
)
if /i "%~1"=="--import-only" goto import
if exist "%cache%\global_script_class_cache.cfg" if exist "%cache%\import-complete" goto play
:import
  echo Preparing pixel game resources. Please wait...
  start "" /wait /b "%pixelGodot%" --headless --audio-driver Dummy --path "%~dp0." --editor --import --quit --log-file "%cache%\import.log"
  if errorlevel 1 exit /b 1
  >"%cache%\import-complete" echo OK
  if /i "%~1"=="--import-only" exit /b 0
:play
start "" "%pixelGodot%" --path "%~dp0."
endlocal
