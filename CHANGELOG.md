# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Removed
- **Double-click camera focus**: double-clicking no longer raycast-focuses the
  free-cam target; the feature (and its code) is gone.

### Changed
- **Faster free-cam navigation**: base fly speed +20 % (`BASE_SPEED`
  0.4375 → 0.525 m/s).
- **VHS pause effect processed at cinematic 24 fps**: the freeze-frame grain,
  dropout and logo-jitter clocks now quantize to 24 Hz instead of 10–12 Hz.

### Added
- **Keybind hints in the UI strip**: a compact always-visible reference under
  the `?` help button lists all camera/input shortcuts.

## [1.1.0] - 2026-12-29

### Changed
- **Unified camera cycle on one key**: `Tab` cycles free-cam → duck-cam → fish-cam →
  free with seamless eased transitions; the old `C`/`F` bindings are gone.
- **Tank-snug free-cam leash**: free-cam focus clamp and max distance tightened to
  the 1.2 m tank (max orbit distance 2.0 m) so the tank can never leave the frame.
- **All fish 25 % larger** at spawn (`FISH_SCALE := 1.25`), depth bands and
  spawn-height clamps recompute automatically.
- **Glass imperfections now visible from all sides**: panes render double-sided
  (grime/scratches read from inside the water too), scratch amplitude up, new
  dirt-mask channel using `T_leakage_brush_2k.png`.
- **Compact UI strip**: the tech-demo panel is a narrow vertical strip with
  single-glyph segmented buttons; the long hint text moved into a `?` tooltip.
- **Glow toned down** (`glow_intensity` 0.25 → 0.10) for a natural lens glow
  instead of haze.
- **Duck floats higher** (`WATERLINE_FRAC` 0.30 → 0.15).
- **Natural aquarium LED rig replaces the RGB strip**: the old hue-cycling
  `scripts/rgb_lights.gd` is replaced by `scripts/aquarium_lights.gd`, a
  blackbody/CCT-modeled day/moonlight fixture rig (main white ≈7000 K, warm-white
  accents, deep-blue moonlight night channel). The UI now has a single unified
  day/moonlight cycle button (hotkeys 1/2). See
  [docs/aquarium-lighting-research.md](docs/aquarium-lighting-research.md).
- **Main-light-source coupling**: the water surface tint + Snell-refracted lamp
  path, sand caustic color/strength, volumetric fog emission and the GLB emissive
  LED chip materials all track the rig's current spectrum and level each frame.
- **HDRI downscaled in place**: `cinema_lobby_8k.hdr` (102 MB) replaced by
  `cinema_lobby_4k.hdr` (4096×2048, ~26 MB), resampled headless in Blender.

### Added
- **Performance overlay** (`P`): top-right chip with FPS (1 s window),
  0.1 % low FPS (~60 s ring buffer) and per-process VRAM via a best-effort
  `nvidia-smi` poll (hidden entirely when nvidia-smi is absent).
- Per-channel glass dispersion (R 1.505 / G 1.510 / B 1.518) in
  `shaders/glass.gdshader` for subtle chromatic fringing at grazing angles.
- `--auto-shot` now also captures a `moonlight_01.png` frame after crossfading
  the rig to night mode (day/moonlight visual regression check).
- `--mute` cmdline flag silences ambient audio for headless/debug harness runs.

### Fixed
- Intermittent `2 ObjectDB instances were leaked at exit` warning: audio stream
  references are now released during live processing (two frames before quit)
  instead of tree teardown, so the audio driver stops playback before ObjectDB
  teardown races the shutdown. Verified: 10/10 harness runs with empty stderr.
- Standalone exports no longer log `Could not create directory:
  'res://screenshots'` engine errors: exported builds write screenshots to
  `user://screenshots` (the Windows preset now defines the `standalone` feature).

### Removed
- `shaders/led.gdshader` (unreferenced dead code) and `scripts/rgb_lights.gd`.
## [1.0.0] - 2026

First public release.

### Added
- **Fish school**: 5 species (cardinal tetra, panda corydoras, platy, guppy, honey
  gourami) with skinned 9-bone rigs, traveling body-wave animation, tail flick,
  pectoral flap, and schooling AI (wander, wall avoidance, separation/alignment/
  cohesion, banking). Per-species parameters in `assets/fish/species_parameters.json`.
- **Physical water surface**: analytic ripple normals, Schlick fresnel with water
  IOR 1.333, Beer-Lambert per-channel absorption, GGX specular; the duck and
  bubbles inject real wake ripples into the sampled wave field.
- **Rubber duck companion**: spring-damper buoyancy riding the analytic wave
  field, click-to-quack (spawns a ripple), duck-cam follow mode.
- **Bubbles, suspended motes and caustics** with duck/bubble wake interaction.
- **RGB LED strip**: phase-offset animated bars driving emissive geometry and
  scene light.
- **Refractive glass tank** (IOR 1.51) and procedural sand substrate.
- **VHS pause screen**: ESC freezes the last frame through scanline / tape-grain /
  head-switching-noise shaders.
- **Fully procedural audio**: underwater ambience, duck quack and UI clicks are
  synthesized WAVs generated at startup — zero audio assets.
- **Tech-demo UI panel** with on-screen toggles and hotkeys.
- **Experimental ray-tracing hook** (`--rt` flag) via a vendored MIT community
  extension; degrades gracefully to the raster path on stacks without hardware
  acceleration structures.
- Fly camera, fish-cam, orbit shots, screenshot key (F12), CLI flags
  (`--auto-shot`, `--rt`, `--pause-test`, `--iso=<species>`).
- Standalone Windows export preset producing a single self-contained
  `Aquarium3D.exe`.

### Notes
- Rendering: Forward+ with MSAA 2× + TAA, SDFGI, SSIL, SSAO, screen-space
  reflections, volumetric fog, ACES tonemapping. By design the project uses **no**
  DOF, blur, vignette or chromatic-aberration post effects.
- See [docs/ASSET_LICENSES.md](docs/ASSET_LICENSES.md) for the full asset
  attribution table and [docs/EXPORT.md](docs/EXPORT.md) for the build pipeline.

[1.0.0]: https://github.com/SakiSkai/aquarium3d/releases/tag/v1.0.0