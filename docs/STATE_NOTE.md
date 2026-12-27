# Aquarium state note (persistent, post vertex()-fix)

## ROOT CAUSE (settled)
In this Godot 4.8 build, writing POSITION or a varying inside zero-arg void vertex()
SILENTLY kills the whole draw call (no compile error). COLOR write in vertex() is fine;
COLOR read in fragment() COMPILES AND WORKS (verified: full run exit 0, stderr 0 B).
Fix shipped: dome/water/led/fish shaders are now fragment-only (no vertex()).

## Done this session
- shaders/dome.gdshader rewritten = proven S3 form (unshaded, cull_disabled, no vertex,
  texture(env_tex, UV).rgb * exposure -> ALBEDO+EMISSION). DOME RENDERS (top band mean 222,233,237).
- shaders/water.gdshader fragment-only: plane_size uniform vec2(1.176,0.476), UV->object XZ,
  analytic ripple normals, fresnel+spec, ALPHA.
- shaders/led.gdshader fragment-only: uniform hue_base solid color; rgb_lights.gd now makes
  ONE ShaderMaterial per bar with phases [0,0.25,0.5,0.75]; intensity reduced 12->5 (was blown out).
- shaders/fish.gdshader fragment-only: reads COLOR.r/.g (dorsal/fin) directly in fragment();
  undulation moved to fish.gd script (yaw wiggle: _und_speed, _wig_phase vars; basis *=
  Basis(Vector3.UP, sin(_t*_und_speed+_wig_phase)*0.05*amp)).
- FIRST FULL RENDER VERIFIED: orbit_01 shows HDRI bg, tank rim, glass, water region, sand,
  rocks, plants, LED glow, tech UI. exit 0, stderr 0 B.
- main.gd _place_model clamp FIXED: glTF meshes are NOT centered on node origin
  (namaqualand_rocks_01 local center x~-0.45 poked 0.33 m through left glass). Clamp now folds
  rotated+scaled AABB center offset (ox/oz) into px/pz bounds. Edit applied (tag C7BE).
- VERIFIED (run after clamp+LED fixes): full scene renders — tank/glass/water/sand/rocks/
  plants/LED/HDRI all present; decor clamp keeps everything inside the glass.
- FISH SIZE BUG fixed: main.gd SPECIES "size" is a quarter-length (fish.gd: L = size*4).
  Old values made tetras 12 cm, corys 18 cm, gold 36 cm (the "giant white shell" blob).
  New: tetra 0.015 (6 cm), cory 0.019 (7.6 cm), gold 0.04 (16 cm). scratch_probe*.gd deleted.
- Remaining: 11-config iso suite rerun (background); user reconcile (audio/duck quack need ears).
- EXPORT PIPELINE DONE (see docs/EXPORT.md): build\Aquarium3D.exe = single portable
  ~164 MB file, no installer. HARD RULE: never use PackedScene.GEN_EDIT_STATE_MAIN in
  shipped code — 0xC0000005 crash in non-tools builds. Use GEN_EDIT_STATE_DISABLED.

## Rules
- NEVER dof/blur/vignette/chromatic (hard user rule).
- All files in C:\AI\aquarium3d; Godot portable tools/godot/.
- Run: cmd /c ".\tools\godot\Godot_console.exe --path . --auto-shot 2> err 1> out"; 0/133 B stderr OK.
- Edit tool: PUT ranges need trailing colon AND every body row prefixed '+', body on own lines.
- User's visible windows are my --auto-shot launches; keep brief, apologize.

## Photorealism pass (2026-12-27) � engine API facts discovered by probing
- Skeleton3D.add_bone takes ONE arg (name: String) in this build; hierarchy via set_bone_parent(bone, parent).
- Mesh skin arrays: Mesh.ARRAY_BONES (PackedInt32Array, 4/vert) + Mesh.ARRAY_WEIGHTS (PackedFloat32Array, 4/vert). NOT ARRAY_BONE_INDICES; weights are float32, not PackedVector4.
- Vector4(x,y,z,w) constructor exists; PackedVector4() does not.
- StandardMaterial3D has no 'specular' property (Godot 3 remnant warning); use clearcoat.
- WorldEnvironment.compositor (Compositor) -> compositor_effects array hosts CompositorEffect at runtime; effect sets EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT itself.
- True_Ray_Tracing addon vendored (addons/True_Ray_Tracing, MIT, pure GDScript). --rt flag attaches it in hybrid mode; hardware RT accel structures REJECTED on this stack ('OpTypeAccelerationStructureKHR is not supported yet') -> RT inert here, degrades gracefully.
- Fish now skinned: 9-bone rig, traveling wave posed per-frame in fish.gd (_pose_skeleton). Verified: 0 stderr lines, 336.6 fps (baseline 337.8).
- Water/glass shaders now physical: Schlick F0 from IOR (water 1.333, glass 1.51), Beer-Lambert absorption, GGX specular.
- Duck rides the same analytic ripple field as the water shader (duck.gd _wave_height/_wave_gradient mirror water.gdshader).
- Full report: docs/FINAL_REPORT.md
