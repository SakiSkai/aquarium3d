# Aquarium 3D

An underwater aquarium diorama rendered in real time with **Godot 4.8** (Forward+ / Vulkan):
refractive glass, physically-based water, a skinned & animated fish school, bubbles,
a rubber-duck companion that rides the actual wave field, a natural day/moonlight
aquarium LED rig, and a VHS-style pause screen. Everything you see is generated or
animated at runtime — there are no pre-baked videos or post-processing blurs.

![Day orbit](docs/img/day_orbit.png)

| | |
|---|---|
| **Engine** | Godot 4.8-stable, Forward+ (Vulkan) |
| **Language** | GDScript (no C# / GDExtension) |
| **License** | Code: [MIT](LICENSE) · Assets: see [docs/ASSET_LICENSES.md](docs/ASSET_LICENSES.md) |
| **Status** | Technology demo — actively developed |

## Features

### Implemented
- **Fish school** — 5 species (cardinal tetra, panda corydoras, platy, guppy, honey
  gourami) with skinned 9-bone rigs, a traveling body wave posed per-frame, tail flick,
  pectoral flap, and schooling AI (wander, wall avoidance, separation/alignment/cohesion,
  banking). Per-species swim parameters live in `assets/fish/species_parameters.json`.
- **Physical water** — analytic ripple normals, Schlick fresnel with water IOR 1.333,
  Beer-Lambert per-channel absorption, GGX specular, Snell's-law lamp refraction at the
  water surface coupled to the LED rig; the duck and bubbles inject real
  wake ripples into the same field the shader samples.
- **Rubber duck** — spring-damper buoyancy riding the analytic wave field, click to quack
  (which spawns a ripple), duck-cam follow mode.
- **Bubbles, suspended motes, caustics** — procedural particle-ish systems with duck/bubble
  wake interaction. Bubbles rise under buoyancy, drift with water, stay inside the tank,
  and inject a surface ripple when they pop.
- **Interactive sand and pebble bed** — 2K sand/pebble maps, an instanced fine pebble layer,
  static floor collision, and local settling/kick-up events driven by fish near the substrate.
  Future floor decor can use the substrate's shared disturbance API.
- **Natural aquarium LED rig** — day/moonlight fixture modelled from real aquarium LED
  specs (main white ≈7000 K, warm-white accents, deep-blue moonlight night channel);
  no RGB hue cycling. The rig is the scene's main light source: water surface tint,
  sand caustics, volumetric fog and the GLB emissive chip materials all track it.
  Research notes in [docs/aquarium-lighting-research.md](docs/aquarium-lighting-research.md).
- **Glass tank** — refractive glass shader, IOR 1.51 with per-channel dispersion
  (R 1.505 / G 1.510 / B 1.518) for subtle chromatic fringing at grazing angles.
- **VHS pause screen** — ESC freezes the last frame and runs it through scanline/grain/
  tracking-tear shaders (scanlines, tape grain, head-switching noise).
- **Fully procedural audio** — underwater ambience, duck quack and UI clicks are synthesized
  WAVs generated at startup; zero audio assets.
- **Tech-demo UI panel** — on-screen toggles + number-key hotkeys for environment/debug options, including hybrid hardware ray tracing when supported.

### Experimental
- **Ray tracing hook** (`--rt`) — vendored MIT community extension providing RT shadows and
  1-bounce GI in hybrid mode. On the reference stack (Godot 4.8 stable + recent NVIDIA driver)
  the engine rejects hardware acceleration structures (`OpTypeAccelerationStructureKHR is not
  supported yet`), so it degrades gracefully to the raster path. Kept as an opt-in flag so it
  can be re-tested on other driver/engine combinations.

### Rendering notes
Forward+ with MSAA 2× + TAA, SDFGI, SSIL, SSAO, screen-space reflections, volumetric fog and
ACES tonemapping. By design this project uses **no** DOF, blur, vignette or chromatic
aberration post effects — the look comes from the shaders and lighting, not post-processing.

## Controls

| Key | Action |
|---|---|
| `ESC` | Pause / resume (VHS freeze-frame) |
| `Tab` | Cycle camera: free → duck-cam → fish-cam → free |
| `P` | Toggle the performance overlay (visible by default; FPS, 0.1% low, VRAM) |
| `←` / `→` | Cycle the focused fish (activates fish-cam) |
| `1`–`5` | Tech-demo panel toggles (light mode, glow, fog, sound, ray tracing) |
| `F12` | Screenshot |

Fly camera (`scripts/fly_camera.gd`): `WASD` move, `Space`/`Shift` up/down,
`R` reset; any movement input releases a locked follow-cam.

Command-line flags: `--auto-shot` (screenshot smoke test: orbit day, underwater,
  orbit 2, then a moonlight-mode frame),
`--rt` (ray-tracing extension, see Experimental), `--pause-test`,
  (`--auto-shot`, `--rt`, `--pause-test`, `--shot-view=<default|duck|fish>`,
  `--iso=<species>`, `--mute` (silences ambient audio; use for debug/harness runs)).

## Requirements

- **Godot 4.8-stable** ([download](https://godotengine.org/download)) — Forward+ compatible
  GPU (Vulkan 1.3+ recommended). No other dependencies: no GDExtension, no C# build, no
  network access at runtime.

## Run from source

```
godot --path . 
```

or open the project folder in the Godot editor and press **F5**. On Windows you can also
double-click `Play-Aquarium3D.bat` if you have placed a portable 4.8 engine binary at
`tools\godot\` (see [docs/EXPORT.md](docs/EXPORT.md)).

## Build a standalone Windows build

See [docs/EXPORT.md](docs/EXPORT.md). Short version: install the 4.8-stable export
templates, then

```
godot --headless --path . --export-release "Windows Desktop" build/Aquarium3D.exe
```

## Project layout

```
project.godot            engine config (Godot 4.8, Forward+)
scenes/main.tscn         main scene
scripts/                 all game logic (GDScript)
shaders/                 water, glass, sand, bubbles, duck, VHS, dome
assets/fish/             fish GLB models + textures + species parameters
assets/models/           Proto A tank and Iwagumi aquascape GLB; Blender source is retained under blender_source/
assets/hdris/            environment HDRI (Poly Haven, CC0)
assets/textures/         substrate textures (Poly Haven, CC0)
addons/True_Ray_Tracing/ vendored MIT ray-tracing extension
docs/                    export guide, asset license log, final report
tools/                   (local only, git-ignored) portable engine binary
```

## Documentation

- [CHANGELOG.md](CHANGELOG.md) — version history
- [docs/ASSET_LICENSES.md](docs/ASSET_LICENSES.md) — every asset, its source and license
- [docs/EXPORT.md](docs/EXPORT.md) — standalone export pipeline and hard-won gotchas
- [docs/FINAL_REPORT.md](docs/FINAL_REPORT.md) — rendering/architecture deep-dive
- [CONTRIBUTING.md](CONTRIBUTING.md) — how to contribute

## Credits

- Third-party textures/models: Poly Haven (CC0) — full table in
  [docs/ASSET_LICENSES.md](docs/ASSET_LICENSES.md).
- Ray Tracing extension: vendored, MIT, `addons/True_Ray_Tracing/`.
- Engine: Godot Engine (MIT).
- Original fish models, duck diorama, shaders and code: this project (see licensing above).
