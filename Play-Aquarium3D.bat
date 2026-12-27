@echo off
rem Launches Aquarium 3D with the bundled portable Godot runtime.
pushd "%~dp0"
tools\godot\Godot.exe --path . %*
popd