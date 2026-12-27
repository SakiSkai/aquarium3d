# Export pipeline — standalone portable Windows .exe

## Deliverable
- `C:\AI\aquarium3d\build\Aquarium3D.exe` — **single self-contained file** (~164 MB).
  All PCK data (HDRI, textures, glTF models, shaders) is embedded inside the exe.
  No installer, no external files, no Godot runtime needed on the target machine.
  Copy the one file anywhere (USB stick, another PC) and double-click to play.
- `C:\AI\aquarium3d\Play-Aquarium3D.bat` — dev convenience launcher (runs the
  project through the portable editor binary; not needed for distribution).

## Requirements on the build machine
- Portable Godot **4.8.stable.official.6b1d9928d** in `tools\godot\` (pinned in `tools\VERSION.txt`).
- Export templates installed at `%APPDATA%\Godot\export_templates\4.8.stable\`.
  Both `windows_debug_x86_64.exe.tpz` and `windows_release_x86_64.exe.tpz`
  must be present even for a release export.
- `export_presets.cfg` at the project root defines the **"Windows Desktop"** preset.
- The `build\` output directory must exist before exporting.

## Build command
```
cmd /c "cd /d C:\AI\aquarium3d && .\tools\godot\Godot.exe --headless --path . --export-release ""Windows Desktop"" build\Aquarium3D.exe"
```

## Hard rules learned the hard way
1. **`PackedScene.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)` crashes exported
   (non-tools) builds with 0xC0000005** — prints
   `ERROR: Edit state is only for editors, does not work without tools compiled.`
   Always use `PackedScene.GEN_EDIT_STATE_DISABLED` in code that ships
   (see `scripts\main.gd` `_place_model`).
2. A zero-arg `void vertex()` that writes `POSITION` or a `varying` silently
   kills the whole draw call in this 4.8 build. Keep shaders fragment-only
   where possible (all 4 affected shaders already rewritten).
3. Screenshots in auto-shot mode write to `res://screenshots`; in an exported
   build `res://` is inside the PCK, so verify where they land on the target.

## Smoke test
Run the exported exe with `--auto-shot`; it takes 3 screenshots (orbit_01,
underwater_01, orbit_02) and quits after ~7.5 s. A healthy run has an
empty stderr and a diag report on stdout ending with the scene child census.