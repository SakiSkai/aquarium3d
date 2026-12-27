# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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