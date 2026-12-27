# Photorealism Pass — Final Report

Date: 2026-12-27 · Engine: Godot 4.8.stable.official.6b1d9928d (portable, `tools/godot`) · Baseline git commit: `4d690a6`

## 1. Initial project assessment

The project was a fully procedural aquarium tech demo: everything (tank, fish, water,
bubbles, duck) is generated at runtime by `scripts/main.gd`; fish geometry is lofted
procedurally (`scripts/fish_mesh.gd`); six hand-written spatial shaders. Prior session
had already fixed a fatal engine quirk (see below) by making all shaders fragment-only.

Main weaknesses found at audit:
- Fish were rigid: undulation was a whole-body yaw wiggle, no skeleton, no skinning.
- Water/glass shaders used ad-hoc fresnel/exponent terms, no physical IOR or absorption.
- Bubbles were billboarded sprites with emissive fake glow.
- Duck bobbed on a fixed sine, unrelated to the rendered water surface.
- No hardware ray tracing; GI was SDFGI+SSIL+SSAO only.

## 2. Detected GPU

NVIDIA GeForce RTX 4070, 12 282 MiB VRAM, driver 621.47 (Vulkan 1.4.357), Forward+.
Hardware RT capable per `nvidia-smi`; however see §5 — the RT acceleration structures
are rejected by this engine/driver combination at runtime.

## 3. Rendering architecture selected

Forward+ / Vulkan, unchanged: MSAA 2x + TAA, SDFGI, SSIL, SSAO, SSR, volumetric fog
(density 0.005), ACES tonemap. No post-processing added (hard rule: no DOF/blur/vignette/
chromatic aberration — respected; nothing was added to `Environment` post effects).

## 4. Actual GI implementation

Unchanged from baseline and still the primary GI: **SDFGI** (min cell 0.08, max dist 6)
+ **SSIL** + **SSAO** + screen-space reflections. This is single-bounce-ish screen/GI
hybrid, NOT path tracing. The RT extension's one-bounce GI is available behind `--rt`
but is currently inert on this stack (§5).

## 5. Actual ray-tracing implementation

Vendored the community extension "Ray Tracing 1.10" (asset 5657, MIT, pure GDScript,
`addons/True_Ray_Tracing/`) behind an opt-in `--rt` command-line flag. It runs in
hybrid mode (keeps Godot's raster image so the custom shaders still render, adds RT
shadows + 1-bounce GI on top).

**Verified status on this machine: hardware RT does not actually engage.** At init the
engine logs `OpTypeAccelerationStructureKHR is not supported yet` once; the extension
degrades gracefully (frame renders identically, orbit-view pixel diff vs normal mode
≈1.2/255 mean RGB; FPS 295 vs 337). So Mode A hardware RT is *implemented and wired
but non-functional on this Godot 4.8 build + driver 621.47 stack*. It is kept as a
flag so it can be re-tested on other drivers/engines without code changes.

## 6. Genuine path tracing?

**No.** No progressive multi-bounce path tracer exists in Godot 4.8 stable, and the
verified RT extension on this stack fails to create acceleration structures (§5).
Claiming path tracing here would be false; the honest state is raster + SDFGI/SSIL/SSAO
with an inert RT hook.

## 7. Fish rigging and animation changes

- `scripts/fish_mesh.gd` now emits **skin data**: `Mesh.ARRAY_BONES` (PackedInt32Array,
  4 bone indices/vertex) + `Mesh.ARRAY_WEIGHTS` (PackedFloat32Array, 4 weights/vertex —
  this build's required types, discovered by probing). 9-bone rig: root/head, 4 spine,
  2 caudal, 2 pectoral; body vertices blend smoothly between adjacent spine bones
  (smoothstep weights); dorsal/anal fins follow the nearest spine bone; caudal fan split
  peduncle/tail; pectoral fins bound to their own bones; **new eyeball geometry** bound
  to the head bone (eye flag via vertex-color alpha channel).
- `scripts/fish.gd` builds a real `Skeleton3D` (this build's API: `add_bone(name)` +
  `set_bone_parent`, probed and adapted) and poses it every frame with a **traveling
  body wave**: phase lag ≈0.95 rad/bone propagating head→tail, amplitude envelope growing
  posteriorly (pow 1.35), frequency tied to swim speed, plus gentle vertical undulation,
  tail flick on the caudal bones, pectoral flap, and a tiny head stabilization counter-roll.
  The old whole-body yaw wiggle is gone.
- Steering AI (wander, wall avoidance, schooling separation/alignment/cohesion, banking)
  preserved unchanged.

## 8. Water and glass improvements

- `shaders/water.gdshader`: Schlick fresnel with real water IOR 1.333 (F0≈0.02),
  Beer-Lambert path-length absorption (per-channel extinction, red dies first — water
  darkens/colours with optical path), GGX sun specular, two extra capillary ripple
  octaves, lower base alpha (clearer water).
- `shaders/glass.gdshader`: dielectric F0 from IOR 1.51, Snell refracted screen-space
  bend, Beer-Lambert thickness tint (grazing angles look through more glass), subtle
  scratch modulation.
- Sand caustics (existing voronoi projection) unchanged; caustics on fish/duck remain
  projected-only via the sand (see §14).

## 9. Bubble simulation improvements

- New `shaders/bubble.gdshader`: fresnel rim + transparent core + sharp specular glint
  (replaces emissive billboard fake-glow material).
- `scripts/main.gd`: added a second micro-bubble stream (36 particles, finer/slower)
  near the rocks alongside the main 48-particle stream; both use buoyancy-driven
  upward gravity with size/velocity variation.

## 10. Duck physics improvements

- `scripts/duck.gd`: the duck now samples the **same analytic ripple field the water
  shader renders** (`_wave_height`/`_wave_gradient` mirror the shader), so it bobs,
  pitches and rolls in response to actual surface movement instead of a fixed sine.
- Material: clearcoat 0.35 / clearcoat roughness 0.22 for a molded-PVC dielectric look
  (note: this build's StandardMaterial3D has no `specular` property — Godot 3 remnant
  removed after a warning was observed).

## 11. Materials and lighting improvements

- `shaders/fish.gdshader`: eye channel (glossy dark, roughness 0.05), view-angle
  iridescence (grazing-angle hue shift, per-species `iridescence` uniform), scale
  relief grid, translucent fins with ray structure, tuned roughness/metallic per region.
- `scripts/plant_sway.gd` (new): subtle node-level water sway for the pachira plants
  (engine-build-safe; no vertex() writes).
- Lighting rig unchanged (sun + fill + restrained RGB bars) — it was already physically
  toned down in the prior session; no oversaturation introduced.

## 12. All modified and created files

Modified: `scripts/main.gd`, `scripts/fish.gd`, `scripts/fish_mesh.gd`, `scripts/duck.gd`,
`shaders/water.gdshader`, `shaders/glass.gdshader`, `shaders/fish.gdshader`.
Created: `shaders/bubble.gdshader`, `scripts/plant_sway.gd`, `addons/True_Ray_Tracing/*`
(vendored MIT extension), `docs/FINAL_REPORT.md` (this file), STATE_NOTE update.

## 13. Performance measurements

Identical measurement method (portable editor, `--auto-shot`, 7.5 s windowed run,
1600×900, RTX 4070):
- Baseline (commit `4d690a6`, measured from a git worktree): **337.8 avg FPS**
- After all changes (normal mode): **336.6 avg FPS** — within noise, no regression.
- After changes with `--rt`: 295.3 avg FPS (RT pass overhead; RT inert on this stack).
All runs: exit 0; normal mode stderr **0 lines** (clean).

## 14. Known limitations

- **Hardware RT inert** on this engine/driver stack (§5). `--rt` is wired and degrades
  gracefully; re-test on another driver/engine build.
- This engine build kills the draw call when `vertex()` writes POSITION (documented in
  STATE_NOTE by the prior session); all deformation is therefore CPU/skeleton-side.
  Water surface displacement, plant vertex sway and bubble fluid interaction are
  fragment/script-side approximations as a result.
- Caustics are projected on sand only; fish/duck/decor do not receive caustic light
  (would need light-projected caustics or RT caustics).
- Fish eyes are simple skinned spheres; no corneal refraction.
- Water is a single analytic ripple field (no Gerstner/FFT, no bubble/duck wake
  displacement) — appropriate for aquarium scale per spec §8.
- Duck buoyancy is kinematic (wave-synced), not a rigid-body simulation.

## 15. Remaining work

- Re-test `--rt` on a driver/engine combination where acceleration structures are
  accepted; if accepted, switch sun shadow off and evaluate full-RT mode for glass/water.
- Optional: wake displacement around duck/bubbles (interaction height-map), caustics on
  fish via light projection, FFT-free shallow-water compute sim if more surface life wanted.
- Export build refresh (`docs/EXPORT.md` pipeline) when the user wants a shipped .exe.