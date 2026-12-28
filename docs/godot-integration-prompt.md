# Godot Integration Prompt — handoff from Blender drafting session

Copy everything below this line into the new session.

---

## Task: Import the finished aquarium frame prototypes into the Godot 4.x project and make them the real tank

You are working in the existing Godot project `C:\AI\aquarium3d`. A Blender drafting session has finished approved prototype models of the aquarium frame + lighting rig. Your job is the Godot-side integration: replace the old placeholder aquarium geometry and old RGB lighting, reconcile dimensions, and adjust the existing contents (sand, rocks, fish, duck, etc.) so everything fits seamlessly. Nothing about the frame design is open for redesign — the GLBs are final drafts; only integration-side changes are in scope.

### Assets (already built and audited — do not re-export from Blender unless the user asks)

- `C:\AI\aquarium3d\assets\models\proto_a_slab_rimless.glb` — 17.1 MB, 48 nodes. Modern rimless slab tank on a welded square-tube steel cradle with an overhead finned C-channel aquarium lamp on twin chamfered square-tube posts (brass foot plates, brass trim/screws).
- `C:\AI\aquarium3d\assets\models\proto_b_bow_caprail.glb` — 3.2 MB, 98 nodes. Alternative design: bowed curved front pane, plinth base, cap rail with glow band.
- Normalised 2K texture maps in `C:\AI\aquarium3d\assets\textures\fab\normalized\`:
  - `T_metal_sheet_basecolor_2k.png`, `T_metal_sheet_roughness_2k.png`, `T_metal_sheet_normal_2k.png` — frame metal (already baked into the GLB materials as direct image links).
  - `T_leakage_brush_2k.png` — water staining mask. **NOT in the GLB** (was a Blender Mix overlay); apply Godot-side to the water shader.
  - `T_scratches_brush_2k.png` — glass scratch brush mask. **NOT in the GLB** (was a Blender Mix overlay on roughness); apply Godot-side to the front pane glass.
  - `T_brushed_aluminum_rough_2k.png` — exported for reference only; the lamp deliberately has NO scratch streaks (user directive v7.1). Do not add it.
- Pre-existing Godot content textures (from another session, reuse not replace): `assets\textures\pebbles_{diff,normal}_2k.jpg`, `sand_01_{diff,normal,rough}_2k.jpg`.
- Audit report: `C:\AI\aquarium3d\docs\protoA_audit.md`; full version history in `C:\AI\aquarium3d\docs\prototype-state-note.md`.

### Blender-side dimensions (source of truth)

- Tank: length `TL = 1.20 m`, width `TW = 0.45 m`, glass height `GH = 0.45 m`, glass thickness `GT = 0.008 m`.
- Proto A z-stack (floor of cradle = 0): cradle 0→0.04; bottom glass 0.04→0.048; walls 0.048→0.498; gasket →0.4995; lamp housing bottom 0.658; ceiling 0.691; LED emit plane 0.6882; fin tops 0.710.
- Proto B z-stack: plinth 0→0.118; bottom glass →0.126; walls →0.576; cap rail →0.604.
- The existing Godot scripts use `TANK_D = 0.5` and `TANK_H = 0.6` — these no longer match the models. Decide per constant: either adjust the Godot constants to the model dims or scale the GLB instances; do not silently leave a mismatch. Interior water volume must stay plausible for fish/contents.

### LED anchor contract (empty nodes inside the GLBs — drive the new lighting from these)

- Proto A: 24 `A_LED_*` chips at ~48 mm pitch on the lamp PCB — runs: 16 cool (centre), 4 warm left (`warmL`), 4 warm right (`warmR`); 5 `A_OMNI_*` fill points; 1 strip empty `A_STRIP_lamp`.
- Proto B: 72 `A_LED_*`-style chip empties — runs back 25 / front 25 / left 11 / right 11; 5 OMNI; 4 strips `B_STRIP_{back,front,left,right}`.
- The old RGB lighting is scripted in `scripts/rgb_lights.gd` and driven from `scripts/main.gd`; the scene root is `scenes/main.tscn`. Read those first, then re-target the light rig onto the anchor empties (attach `Light3D` nodes parented to the anchors rather than hard-coded coordinates). Keep the existing colour-channel behaviour (cool/warm runs in A; per-wall channels in B) unless the user asks otherwise.

### Required work

1. **Audit first**: read `scenes/main.tscn`, `scripts/main.gd`, `scripts/rgb_lights.gd`; list every node/constant that references the old aquarium mesh, tank dims, or light positions. Report the list before deleting anything.
2. **Replace old aquarium + RGB lighting** with the new GLBs (instantiate as scenes; both protos loadable — default Proto A, expose Proto B via the existing variant/CLI mechanism in `main.gd` if one exists, otherwise a simple toggle).
3. **Reconcile dimensions** (`TANK_D`, `TANK_H`, water surface height, camera framing) with the model's real stack-up above.
4. **Shader-side effects the GLB dropped**: Leakage brush → subtle multiply into the water/base-color shader (fac ≈ 0.18); Scratches brush → subtle roughness variation on the FRONT pane only (fac ≈ 0.05 — near-invisible at normal view, visible when zoomed in). Keep these subtle; the user explicitly wants minimal glass imperfection.
5. **Adjust contents for seamless fit**: sand bed, rocks/pebbles, fish bounds, duck and any other props — reposition/rescale so they sit inside the new interior volume without intersecting glass, floor, or frame; fish swim volume must respect water surface and tank walls; sand/rocks must not float or clip. Use the existing `sand_01_*` / `pebbles_*` textures.
6. **Verify**: run the project (`Play-Aquarium3D.bat` or `godot --path`), capture screenshots of both protos (bright/normal lighting — the user dislikes black-background renders), and check: no overlapping geometry, no floating props, LEDs glow through the opal diffuser, scratches only on front pane, water staining subtle, fish stay in volume.

### Hard constraints (user directives)

- Natural, photorealistic, restrained; glass imperfections sub-mm and subtle. No DOF/blur/vignette post effects.
- No overlapping geometry; butt joints / tangent contact only.
- Do NOT reintroduce flat opaque decal cards into the scene — they read as glitch rectangles in dark scenes (removed in v7.2 for this reason).
- Lamp housing stays clean uniform anodised aluminium — no brushed-roughness texture on it.
- Prototype B geometry is frozen; Proto A is the optimised in-scope design.
- Keep unrelated user changes; work natively in Godot 4.x; PowerShell shell.

### Done criteria

Project launches with the new tank as the default, old placeholder mesh and old light rig removed, contents fit the new interior, both protos switchable, screenshots delivered, and a short summary of every constant/file changed appended to `docs/prototype-state-note.md`.