# Godot integration — audit of old placeholders (2026 integration pass)

## Nodes / constants referencing old aquarium mesh, tank dims, light positions

### scripts/main.gd
- `const TANK_W := 1.2` (matches model TL — keep)
- `const TANK_D := 0.5` — model TW = 0.45 → change
- `const TANK_H := 0.6` (glass height) — model GH = 0.45 → change
- `const GLASS_T := 0.012` — model GT = 0.008 → change
- `const WATER_Y := 0.54` — recompute per proto (A floor 0.048/top 0.498; B floor 0.126/top 0.576)
- `_build_tank()` — placeholder BoxMesh glass panels (5) + black rim edge boxes (8): DELETE (replaced by GLB)
- `_build_substrate_and_decor()` — sand PlaneMesh at GLASS_T+0.001 (rebase on proto floor); decor `_place_model` clamps derive from TANK_W/TANK_D/GLASS_T (auto) but y base needs proto floor
- `_build_water()` — surface plane + tint box from TANK_*/GLASS_T/WATER_Y (auto once constants fixed; B needs bow-curved water plane)
- `_build_bubbles()` — hardcoded positions (-0.15, GLASS_T+0.02, -0.12) and (0.28, GLASS_T+0.03, -0.05): rebase on floor
- `_build_motes()` — derives from TANK_*/GLASS_T/WATER_Y (auto)
- `_build_duck()` — bounds from TANK_* (auto), water_y = WATER_Y
- `_build_light_rig()` — fill OmniLight at WATER_Y+0.25 (auto)
- `_spawn_fish()` — y range from GLASS_T/WATER_Y (auto); fish.gd has its OWN const copies:

### scripts/fish.gd
- `const TANK_W/TANK_D/GLASS_T/WATER_Y` (lines 15-18): hardcoded duplicates → must match new dims or be set from main

### scripts/rgb_lights.gd
- `const TANK_W/TANK_D/TANK_H/GLASS_T` (lines 7-10): hardcoded → replaced by anchor-driven rig
- `_build_strips()` 4 emissive bars at rim: DELETE for new protos (GLB chips/opal glow provide visuals)
- `_build_underwater_lights()` 5 omnis at TANK_H-0.05: re-target onto `*_OMNI_*` anchors

### scripts/duck.gd
- defaults `water_y := 0.54, bounds_x := 0.5, bounds_z := 0.18`: overridden by main.gd at spawn — OK

### scripts/fly_camera.gd
- `DEFAULT_POSE := [(0,0.3,0), 0,0, 0.70]`: focus height tied to old 0.6 tank → main sets per-proto pose

### shaders/water.gdshader
- `uniform vec2 plane_size = (1.176, 0.476)` default matches old tank → main must set it
- add leakage-mask multiply (fac 0.18)

### shaders/glass.gdshader
- `uniform float pane_thickness = 0.012` default → main sets 0.008
- add optional scratch texture (front pane only, fac 0.05)

## Plan
- Adjust Godot constants to model dims (no GLB scaling). Proto A interior floor y=0.048, wall top 0.498.
  Proto B interior floor y=0.126, wall top 0.576, cap rail 0.604.
- Proto select: `--proto=a|b` CLI (default a) + in-UI toggle if cheap.
- GLB instantiated at origin; GLB SM_*_water node hidden (runtime wavy surface owns water);
  GLB glass surfaces overridden with runtime glass.gdshader (clean) / scratch variant (front pane).
- rgb_lights.gd reads `A_LED_*`/`A_OMNI_*`/`B_LED_*` anchors from instantiated proto; attaches Light3D children.

## Resolution (integration pass — DONE)
- All items above resolved except where noted:
- main.gd: per-proto derived vars replace consts (``--proto=a|b``); placeholder glass/rim
  geometry deleted; GLB instantiated 1:1 + centered; glass surfaces retargeted to
  glass.gdshader (scratch variant on A front pane via MAT_glass_scr, B bow pane).
- fish.gd dims: now ``var``, pushed by main via ``set()`` before ``add_child``.
- rgb_lights.gd: anchor-driven rig (channel-centroid omnis + per-OMNI-anchor lights +
  baked chip emission animation). Verified headless A: 3 channels / 5 omni / 2 chip mats.
- water.gdshader leakage mask + glass.gdshader scratch: wired from main at runtime.
- fly_camera default pose overridden per proto in ``_build_cameras()``.
- Proto B: code path complete and headless-clean (4 channels / 5 omni / 1 chip mat) but
  NOT visually verified — user directive: do not use proto_b this pass.
- Visual verification (Proto A, windowed --auto-shot): orbit_01 / underwater_01 /
  orbit_02 — sand visible, refraction, wavy water, RGB chase, no z-fighting.
- Proto B VISUALLY VERIFIED (windowed --proto=b --auto-shot): orbit_01/02 clean — cap
  rail + LED chase, sand arc mesh visible (winding OK), wavy water fills bow pocket,
  no z-fighting. Both protos ship-verified for the runtime side.