# Prototype State Note — 2026-12-28

## Status: v5.2 — skill-driven QA/optimisation pass on Proto A; still drafting, NOT imported into Godot

### v5.2 changes (blender-skills pass, applied to Proto A only)
- **Naming convention** (asset-optimization skill): all mesh objects prefixed `SM_`,
  all materials prefixed `MAT_` at the choke points `new_mesh_obj` / `make_mat`.
  Empties keep the Godot anchor contract names (`A_LED_*`, `A_OMNI_*`, `A_STRIP_*`).
- **UVs**: new `unwrap_all()` gate smart-projects every mesh (66° angle limit,
  0.01 island margin) so Fab textures/decals can be mapped later. Audit confirms
  UV = yes on all solid objects (smudge/scratch slivers are single quads — UV
  optional).
- **Brushed-aluminium PBR** (materials skill): `alu` now metal=1.0, rough=0.4,
  aniso=0.6 (Blender-side only; glTF export drops anisotropy, roughness carries).
- **Panel lines**: two 0.8 mm die grooves per side wall cut directly into the
  extrusion profile polygon (topologically safe, zero overlap) framing the brass
  trim band — housing remains one watertight extruded piece.
- **Bug fixes**: smudge decal builder had `sin(0)=0` collapsing every patch to a
  degenerate line (0 tris) — now real rotated rectangles; a harmful global
  `remove_doubles(1e-6)` was removed (it welded butt-joint seams into 4-face
  non-manifold edges, making Proto B worse: 3 → 14).
- **Audit gate**: `audit_scene.py` → `docs/protoA_audit.md`. Proto A 4,076 tris
  (was 4,018; +58 from grooves), 14 mats, 0 loose, transforms applied, UVs present.

### v5.1 render colour management
- Emission strengths normalised for legibility: `led_cool` emis (0.40, 0.68, 1.0) estr 4,
  `led_warm` emis (1.0, 0.48, 0.12) estr 4, RGB channels estr 4, `opal` estr 1 (was 30/8).
  High `estr` values were clipping to pure white in tone mapping and erasing the warm/cool
  distinction; at these values the macro render shows the warm→cool transition clearly.
- `render_present.py` sets the view transform via try/except (AgX → Filmic → Standard);
  the headless OCIO enum lookup via `bl_rna.enum_items` reports only `Standard`, so the
  enum check is unreliable — assign directly and catch.

Rejected by user: v1/v2 prototypes ("geometry overlaps, disconnected parts, model 2 incomplete").
Direction chosen by user: **Modern rimless + hood light**, **2 fully different designs**.

## v5.1 prototypes (headless `blender -b`; builder A=56 objects, B=106; GLB anchor check: A LED=24 cool 16/warmL 4/warmR 4, OMNI=5, STRIP=1)
1. `build_aquarium.py` → `C:\\AI\\aquarium3d\\assets\\models\\aquarium_frame_prototypes.blend`
2. `render_present.py` → PNGs in `C:\\AI\\aquarium3d\\screenshots\\`
   (`protoA_slab_full.png`, `protoB_bow_full.png`, `protoA_slab_closeup.png`,
   `protoA_led_row.png`, `protoA_led_macro.png`, `protoB_bow_closeup.png`)
3. `render_export.py` → GLBs (`proto_a_slab_rimless.glb`, `proto_b_bow_caprail.glb`)

- **Proto A "Slab"** (collections `ProtoA_Slab`), v5.1 per user direction ("make the lamp
  look like an actual lamp … fancy, industrial, sleek lines"):
  rimless tank 1.20×0.45×0.45 on welded steel square-tube cradle; **overhead lamp is now a
  true aluminium extrusion**: single non-convex profile (open C-channel, 4 mm walls, three
  integral heatsink fins, chamfered shoulders) extruded the full tank length — one watertight
  piece, zero intersection volume. Chunky charcoal end caps with chamfered top corners,
  8 brass screw heads coplanar-mounted on the cap faces, brass accent strips on both side
  walls. Arm posts are chamfered octagonal square-tube sections on brass foot plates
  (butt-jointed, no overlap). Under the channel ceiling: white PCB + **24 individually-
  modelled LED chips** (ceramic package + tangent phosphor dome) at ~48 mm pitch — cool-white
  centre run (chips 4–19) + warm-white end segments (0–3, 20–23). Emitting plane
  z = 0.6882; fin tops 0.710. Chip row stays directly visible from below (no diffuser).
- **Proto B "Bow"** (collections `ProtoB_Bow`, unchanged from v4): bow-front tank
  (chord 1.2, sagitta 0.08, R=2.29) on two-tier walnut/charcoal plinth with brass inlay
  band; perimeter cap rail with opal glow slot; charcoal corner posts.

v3 geometry rules still enforced: z derived from resting surfaces; butt joints with 0.3 mm
micro-overlap on glass corners only; water inset 1 mm (no coplanar z-fight); dome chips
tangent to package faces (no intersection volume); no floating parts.

## LED anchor contract (v5, in the GLBs)
Named empty nodes mark where the Godot runtime light rig must attach:
- `<P>_LED_<run>_<NN>`:
  A (v5.1): `cool` ×16 (chips 4–19), `warmL` ×4, `warmR` ×4 — all on the lamp emitting
  plane (z = 0.6882 Blender, chip dome apex), y = tank centreline (0.225).
  B: `front` ×25 on the bow arc, `back` ×25, `left`/`right` ×11 (cap glow mid-height).
- `<P>_STRIP_*` run midpoints: A has a single `A_STRIP_lamp`; B keeps front/back/left/right.
- `<P>_OMNI_<N>` — 5 underwater point lights, mirrors `scripts/rgb_lights.gd`
  (`LIGHT_COUNT=5`, spread ±0.48 m along X, 50 mm below the rim).
Axis mapping on import: Blender +Z up == Godot +Y up; Blender +Y == Godot +Z.
When integrating, `rgb_lights.gd` should read anchor positions from the imported
GLB nodes (by name prefix) instead of hard-coding TANK_W/TANK_D constants.

## Godot integration: NOT done (deferred until user approves drafts)
Pending reconciliation when approved: TW 0.45 vs `TANK_D=0.5`, GH 0.45 vs `TANK_H=0.6`,
Blender Z-up → glTF Y-up → Godot axis handling; wire `--iso=` variants in `scripts/main.gd`;
re-target `rgb_lights.gd` strip/omni placement onto the `*_LED_*` / `*_OMNI_*` anchors.
For Proto A the strip bars move from the (removed) rim glow slots onto the overhead lamp
chips: cool run 6500 K white centre, warm run ~3000 K at the ends.

## Key facts
- Blender 5.3.1 headless is the working transport (GUI MCP clogs); `--python-exit-code 1`.
- Never call `bpy.ops.wm.read_factory_settings()` in the builder (kills MCP addon).
- 5.x gotchas hit: `Scene.node_tree` compositor attr; `Material.use_nodes` deprecated (warns).
## v7 - Fab/Megascans texture integration (2026-12-28)
User supplied 4 Fab listings (all free/personal licence); scraped candidates rejected.
Mapping (wired defensively in build_aquarium.py `wire_textures()`, 6/6 links OK):
- **Brushed Aluminum** (sdixdedc) Roughness -> `MAT_alu` (lamp housing + arm posts).
- **Metal Sheet** (uhwnbcqew) BaseColor/Roughness/Normal -> `MAT_frame` (cradle/cap rails).
- **Leakage** (wlbwadic) Brush mask -> multiply-mixed into `MAT_water` Base Color, fac 0.18 (subtle).
- **Scratches** (wlenbdjc) Brush mask -> MIX-blended into `MAT_glass` Roughness, fac 0.12 (subtle).
Notes:
- `links.new(image, socket)` is invalid in Blender 5.x - must route through a
  `ShaderNodeTexImage` node first.
- Direct image links (alu rough, frame basecolor/rough/normal) are glTF-safe; the two
  Mix overlays (water, glass) are **preview-only in the GLB** - the Godot session must
  apply Leakage/Scratches separately as shader-level effects.
- 8K sources are normalised to 2K PNGs in `assets/textures/fab/normalized/`
  (T_*.png) for the later Godot import. EXR zips intentionally unused.
- Geometry unchanged: audit still green (4,076 tris Proto A, 0 non-manifold, UV yes).

## v7.1 - scratch placement fix (user directive)
- **Lamp (MAT_alu)**: Brushed-Aluminum roughness map NO LONGER linked (was reading as
  scratchy streaks). 2K normalised PNG still exported for reference; lamp is clean
  uniform anodised aluminium (rough 0.4, aniso 0.6).
- **Scratches pack**: moved from all glass to a dedicated `MAT_glass_scr` material
  assigned to the **front-facing pane only** (second slot on `SM_A_walls`, faces with
  y < oy+GT). Other panes + Proto B glass stay clean. fac 0.12, subtle as before.

## v7.2 - glitch rectangle fix
The floating grey rectangles/streaks were the **outer smudge quads + scratch sliver
decals** from `add_imperfections()` - opaque flat cards that read as glitch geometry
in dark scenes. REMOVED (A: 56->51 objects, B: 106->101; ~10 tris each lost).
Inner grime specks (6 tiny octagons per proto) kept - they read as correct sub-mm specks.
Outer scratches now exist ONLY as the Scratches texture on the front pane
(`T_scratches_brush_2k.png` in assets\textures\fab\normalized\), applied shader-side
in the Godot session.

## v7.3 - subtler scratches & decals (user directive)
- **Fewer grime specks**: 6 -> 3 per proto (A objects 51 -> 48, B 101 -> 98).
- **Smaller specks**: radius 1.5-5 mm -> 0.8-2.2 mm.
- **Lower contrast**: grime base colour (0.08,0.1,0.07) -> (0.35,0.38,0.36) -
  specks now sit close to the glass tint instead of reading as hard dark dots.
- **Fainter scratches**: Scratches brush mixed into front-pane Roughness at
  fac 0.05 (was 0.12) - near-invisible at normal view, visible when zoomed in.
- Pipeline green: build A=48 B=98, audit exit 0, GLB anchor contract unchanged.

## v8.0 - Godot integration of finished frame GLBs (integration pass)
- main.gd: `--proto=a|b` selects per-proto dims (PROTOS table); GLB instantiated 1:1
  with a centering offset (A: (-0.6,0,+0.225), B: (0,0,+1.589)); placeholder BoxMesh glass
  panels + black rim boxes removed. GLB glass surfaces retargeted to runtime glass.gdshader
  (MAT_glass_scr -> scratch variant; B bow pane gets the scratch variant). GLB static water
  nodes hidden; runtime wavy water owns the surface.
- Proto B bow: custom arc planform ArrayMesh (water + sand) with metric UVs; tint/mote boxes
  stop at the bow chord. NOT runtime-verified this pass (user directive: proto A only).
- rgb_lights.gd rewritten as anchor-driven rig: scans GLB descendants for `*_LED_*` /
  `*_OMNI_*` empties; one OmniLight3D per LED channel centroid (A: cool/warmL/warmR;
  B: back/front/left/right -> 0/0.25/0.5/0.75 chase) + one per OMNI anchor (X-normalised
  phase x0.35). Baked chip materials (MAT_led_cool/warm, MAT_opal) hue-animated via the
  `emission` property. tech_ui API unchanged. Verified headless: A channels=3 omni=5
  chip_mats=2; B channels=4 omni=5 chip_mats=1.
- fish.gd TANK_W/TANK_D/GLASS_T/WATER_Y: const -> var, pushed by main at spawn; spawn Y
  uses FLOOR_Y. Camera/auto-shot poses derive from (FLOOR_Y+WALL_TOP)/2.
- water.gdshader: leakage mask (leak_tex/leak_fac 0.18); glass.gdshader: scratch_tex/
  scratch_fac 0.05. plane_size/mean_depth/pane_thickness set per proto at runtime.
- Verified (Proto A, windowed --auto-shot): orbit_01/underwater_01/orbit_02 all clean -
  sand visible, glass refraction, wavy water, RGB chase, no z-fighting. Proto B headless
  clean but not visually verified per user directive.
- Import gotcha: `--headless --import` never imports new binaries in this build; a GUI
  editor launch (~45 s) is required whenever new GLB/textures land.

## v8.1 - Proto B visual verification
- Windowed --proto=b --auto-shot pass clean: cap rail + 4-channel LED chase, sand arc
  planform mesh visible (winding correct), wavy water fills the bow pocket, no z-fighting.
  Both protos now runtime-verified.
