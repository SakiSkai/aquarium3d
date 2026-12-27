@echo off
rem Launches Aquarium 3D with a portable Godot 4.8 binary.
rem Place the Godot 4.8-stable console binary at tools\godot\Godot_console.exe
rem (download: https://godotengine.org/download - no installation needed).
setlocal
pushd "%~dp0"
set GODOT=tools\godot\Godot_console.exe
if not exist "%GODOT%" set GODOT=tools\godot\Godot.exe
if not exist "%GODOT%" (
  echo Godot 4.8 binary not found.
  echo Download the portable Windows version of Godot 4.8-stable and place the
  echo executable at tools\godot\Godot_console.exe  ^(see docs\EXPORT.md^),
  echo or add a Godot 4.8 install to your PATH and run: godot --path .
  popd
  exit /b 1
)
"%GODOT%" --path . %*
popd
endlocal
