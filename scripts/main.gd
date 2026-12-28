extends Node3D
## Orchestrator: builds the whole aquarium procedurally at runtime.

## Proto variant table — dims measured from the finished GLBs (frame design is
## FINAL; numbers follow the models, not the other way round). All Z values are
## world-space AFTER the per-proto centering offset is applied by _build_tank().
const PROTOS := {
	"a": {
		"glb": "res://assets/models/proto_a_slab_rimless.glb",
		"offset": Vector3(-0.6, 0.0, 0.225),   # model spans x 0..1.2, z -0.45..0
		"outer_w": 1.2, "outer_d": 0.45,
		"floor_y": 0.048, "wall_top": 0.498, "water_y": 0.4305,
		"inner_hx": 0.592, "z_back": -0.217, "z_front": 0.217,
		"bow": false, "sagitta": 0.0,
	},
	"b": {
		"glb": "res://assets/models/proto_b_bow_caprail.glb",
		"offset": Vector3(0.0, 0.0, 1.589),    # plinth centre in model space
		"outer_w": 1.216, "outer_d": 0.458,
		"floor_y": 0.126, "wall_top": 0.576, "water_y": 0.5085,
		"inner_hx": 0.6, "z_back": -0.261, "z_front": 0.189,  # z_front = bow chord
		"bow": true, "sagitta": 0.08,
	},
}

## Derived per-proto dims — set by _apply_proto() in _ready before any build step.
var TANK_W := 1.2           # outer X width
var TANK_D := 0.45          # outer Z depth
const GLASS_T := 0.008       # pane thickness (both protos)
var WATER_Y := 0.4305        # water surface height
var FLOOR_Y := 0.048         # interior floor (top of bottom glass)
var WALL_TOP := 0.498        # interior wall top
var INNER_HX := 0.592        # interior half-width
var Z_BACK := -0.217         # interior back pane
var Z_FRONT := 0.217         # interior front pane (A) / bow chord (B)
var BOW := false
var BOW_SAG := 0.0
var _proto := "a"
var _glb: Node3D

var _env: Environment
var _sun: DirectionalLight3D
var _cam: Camera3D
var _auto_shot := false
var _mute := false           # --mute: disable ambient audio (harness/debug runs)
var _shot_timer := 0.0
var _shot_stage := 0
var _t := 0.0
var _fps_frames := 0
var _fps_time := 0.0
var _fish: Array = []
var _water_mat: ShaderMaterial
var _sand_mat: ShaderMaterial
var _glass_mat: ShaderMaterial
var _glass_scr_mat: ShaderMaterial
var _lights: Node3D
var _rt := false
var _we: WorldEnvironment
var _ui: CanvasLayer
var _perf_overlay: CanvasLayer
var _quitting := false
var _iso: Array = []
const WakeScript := preload("res://scripts/wake.gd")
const FlyCameraScript := preload("res://scripts/fly_camera.gd")
var _ripples: Array = []      # shared by reference with duck.gd
var _duck: Node3D
var _bubble_wake_next := 0.5  # next bubble-pop ripple time (main._t timebase)
var _paused := false
var _fish_idx := -1          # current fish index for the Tab camera cycle
var _pause_overlay: CanvasLayer
var _pause_test := false
var _pt := 0.0
var _pt_stage := 0
var _shot_view := ""          # --shot-view=default|duck|fish screenshot harness
var _sv_done := false

func _ready() -> void:
	randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--iso="):
			_iso = a.substr(6).split(",")
	for a in OS.get_cmdline_args():
		if a.begins_with("--iso="):
			_iso = a.substr(6).split(",")
	print("[diag] iso filter: ", _iso)
	_auto_shot = "--auto-shot" in OS.get_cmdline_user_args() or "--auto-shot" in OS.get_cmdline_args()
	_rt = "--rt" in OS.get_cmdline_user_args() or "--rt" in OS.get_cmdline_args()
	_pause_test = "--pause-test" in OS.get_cmdline_user_args() or "--pause-test" in OS.get_cmdline_args()
	_mute = "--mute" in OS.get_cmdline_user_args() or "--mute" in OS.get_cmdline_args()
	var _all_args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	for a in _all_args:
		if a.begins_with("--proto="):
			_proto = a.substr(8).to_lower()
			if not PROTOS.has(_proto):
				push_warning("[proto] unknown proto '%s'; using 'a'" % _proto)
				_proto = "a"
		if a.begins_with("--shot-view="):
			_shot_view = a.substr(12)
	if _shot_view != "":
		print("[diag] shot-view harness: ", _shot_view)
	print("[diag] proto: ", _proto)
	_apply_proto()

	# Always processable so ESC can toggle pause back OFF: pausable nodes get no
	# input callbacks while the tree is paused, so without this ESC-to-resume
	# would be dead while paused. Simulation updates are gated in _process.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_environment()
	_build_tank()
	_build_substrate_and_decor()
	_build_water()
	_build_motes()
	_build_bubbles()
	if _iso_on("duck"):
		_build_duck()
	_build_light_rig()
	if _iso_on("led"):
		_build_aquarium_lights()
	_build_cameras()
	_build_ui()
	if _iso_on("fish"):
		_spawn_fish()
	print('[diag] fish spawned: ' + str(_fish.size()))
	_diag_report()
	set_process(true)

	if _mute:
		Audio.set_ambient(false)
func _apply_proto() -> void:
	var p: Dictionary = PROTOS[_proto]
	TANK_W = p["outer_w"]
	TANK_D = p["outer_d"]
	WATER_Y = p["water_y"]
	FLOOR_Y = p["floor_y"]
	WALL_TOP = p["wall_top"]
	INNER_HX = p["inner_hx"]
	Z_BACK = p["z_back"]
	Z_FRONT = p["z_front"]
	BOW = p["bow"]
	BOW_SAG = p["sagitta"]

# ---------------------------------------------------------------- environment
func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.2, 0.27, 0.36)
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_BG
	_env.ambient_light_energy = 0.9
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_exposure = 0.92
	_env.ssao_enabled = true
	_env.ssao_radius = 0.25
	_env.ssao_intensity = 1.4
	_env.ssil_enabled = true
	_env.ssil_radius = 0.6
	_env.ssil_intensity = 0.8
	_env.sdfgi_enabled = true
	_env.sdfgi_min_cell_size = 0.08
	_env.sdfgi_max_distance = 6.0
	_env.volumetric_fog_enabled = true
	_env.volumetric_fog_density = 0.005
	_env.volumetric_fog_albedo = Color(0.48, 0.62, 0.66, 1.0)
	_env.volumetric_fog_emission = Color(0.008, 0.02, 0.025, 1.0)
	_env.volumetric_fog_ambient_inject = 0.28
	_env.fog_enabled = false
	_env.glow_enabled = true
	_env.glow_intensity = 0.10   # toned down: natural lens glow on LED speculars, not haze
	_env.ssr_enabled = true
	_env.volumetric_fog_temporal_reprojection_enabled = true

	# HDRI dome (equirect sphere around everything)
	if _iso_on("dome"):
		var dome := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 40.0
		sm.height = 80.0
		sm.radial_segments = 64
		sm.rings = 32
		dome.mesh = sm
		var dm := ShaderMaterial.new()
		dm.shader = load("res://shaders/dome.gdshader")
		dm.set_shader_parameter("env_tex", load("res://assets/hdris/cinema_lobby_4k.hdr"))
		dome.material_override = dm
		dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(dome)

	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_we = we
	if _rt:
		_attach_ray_tracing(we)

# Opt-in hardware ray tracing (Mode A): True_Ray_Tracing CompositorEffect in
# hybrid mode â€” keeps Godot's own image (so custom shaders still render) and
# adds ray-traced soft shadows + one-bounce GI on top.
func _attach_ray_tracing(we: WorldEnvironment) -> void:
	var rd := RenderingServer.get_rendering_device()
	if rd == null or not rd.has_feature(RenderingDevice.SUPPORTS_RAYTRACING_PIPELINE):
		push_warning("[rt] hardware ray tracing unavailable on this device; continuing without it")
		return
	var eff: CompositorEffect = load("res://addons/True_Ray_Tracing/RayTracing.gd").new()
	eff.hybrid_mode = true
	var comp := Compositor.new()
	comp.compositor_effects = [eff]
	we.compositor = comp
	print("[rt] hybrid hardware ray tracing attached")
	# Avoid double shadows: ray traced shadows replace the sun's shadow map.
	if _sun:
		_sun.shadow_enabled = false

# ---------------------------------------------------------------- tank glass
func _build_tank() -> void:
	# Runtime glass keeps the established refraction look; the GLB's flat imported
	# glass is swapped surface-by-surface in _retarget_glb_materials().
	_glass_mat = ShaderMaterial.new()
	_glass_mat.shader = load("res://shaders/glass.gdshader")
	_glass_mat.set_shader_parameter("tint", Color(0.85, 0.95, 0.93, 1.0))
	_glass_mat.set_shader_parameter("absorption", Color(0.35, 0.62, 0.55, 1.0))
	_glass_mat.set_shader_parameter("pane_thickness", GLASS_T)
	# Imperfections on EVERY pane, subtle but discoverable: brush scratches +
	# faint leakage-brush grime. Proto A's MAT_glass_scr slot and Proto B's bow
	# pane use the same look; the waterline band lives in the shader.
	var scratch_tex := load("res://assets/textures/fab/normalized/T_scratches_brush_2k.png")
	var dirt_tex := load("res://assets/textures/fab/normalized/T_leakage_brush_2k.png")
	_glass_scr_mat = _glass_mat.duplicate()
	for gm in [_glass_mat, _glass_scr_mat]:
		gm.set_shader_parameter("scratch_tex", scratch_tex)
		gm.set_shader_parameter("scratch_fac", 0.15)
		gm.set_shader_parameter("dirt_tex", dirt_tex)
		gm.set_shader_parameter("dirt_fac", 0.35)
	# Instantiate the finished frame GLB at 1:1 (never scaled) and center it.
	var p: Dictionary = PROTOS[_proto]
	_glb = load(p["glb"]).instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
	_glb.position = p["offset"]
	_glb.name = "ProtoGLB"
	add_child(_glb)
	_retarget_glb_materials()

## Swap GLB glass surfaces to the runtime refraction shader and hide the GLB's
## static water block (the runtime wavy surface owns water; no z-fighting).
func _retarget_glb_materials() -> void:
	var mis: Array = []
	_collect_meshes(_glb, mis)
	for m in mis:
		var mi := m as MeshInstance3D
		if mi.name.begins_with("SM_") and mi.name.contains("water"):
			mi.visible = false
			continue
		var am := mi.mesh as ArrayMesh
		if am == null:
			continue
		var touched := false
		for si in am.get_surface_count():
			var rname := _mat_name(am.surface_get_material(si))
			if rname == "MAT_glass":
				touched = true
				var repl: Material = _glass_scr_mat if (BOW and mi.name == "SM_B_bow_glass") else _glass_mat
				am.surface_set_material(si, repl)
			elif rname == "MAT_glass_scr":
				touched = true
				am.surface_set_material(si, _glass_scr_mat)
		if touched:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _collect_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_meshes(c, out)

func _mat_name(m: Material) -> String:
	if m == null:
		return ""
	var rn := String(m.resource_name)
	if rn != "":
		return rn
	return String(m.resource_path).get_file()

# ---------------------------------------------------------------- substrate & decor
func _build_substrate_and_decor() -> void:
	# Sand bed inside the tank
	_sand_mat = ShaderMaterial.new()
	_sand_mat.shader = load("res://shaders/sand.gdshader")
	_sand_mat.set_shader_parameter("albedo_tex", load("res://assets/textures/sand_01_diff_2k.jpg"))
	_sand_mat.set_shader_parameter("rough_tex", load("res://assets/textures/sand_01_rough_2k.jpg"))
	_sand_mat.set_shader_parameter("nrm_tex", load("res://assets/textures/sand_01_normal_2k.jpg"))
	_sand_mat.set_shader_parameter("uv_scale", 2.0)
	_sand_mat.set_shader_parameter("caustic_strength", 1.0)

	if _iso_on("sand"):
		var sand := MeshInstance3D.new()
		if BOW:
			# Proto B: bow-planform mesh fills the bulge pocket between the side
			# panes and the curved bow pane (chord at Z_FRONT, apex Z_FRONT+BOW_SAG).
			sand.mesh = _make_bow_plan_mesh(INNER_HX, Z_BACK, Z_FRONT, BOW_SAG, 64, 24, 2.0 * INNER_HX, Z_FRONT + BOW_SAG - Z_BACK)
			sand.position = Vector3(0, FLOOR_Y + 0.001, 0)
		else:
			var sm := PlaneMesh.new()
			sm.size = Vector2(TANK_W - 2.0 * GLASS_T, TANK_D - 2.0 * GLASS_T)
			sm.subdivide_width = 96
			sm.subdivide_depth = 48
			sand.mesh = sm
			sand.position = Vector3(0, FLOOR_Y + 0.001, 0)
		sand.material_override = _sand_mat
		add_child(sand)

	# Scan models: auto-scale by measured AABB.
	if _iso_on("decor"):
		# max_footprint keeps each model's horizontal extent inside the glass.
		_place_model("res://assets/models/namaqualand_boulder_02/namaqualand_boulder_02.gltf", Vector3(-0.32, 0.0, 0.08), 0.34, Vector3.ZERO, Vector3(1.05, 0, 0.42))
		_place_model("res://assets/models/namaqualand_rocks_01/namaqualand_rocks_01.gltf", Vector3(0.3, 0.0, -0.06), 0.22, Vector3.ZERO, Vector3(1.05, 0, 0.42))
		_place_model("res://assets/models/pachira_aquatica_01/pachira_aquatica_01.gltf", Vector3(0.42, 0.0, 0.12), 0.42, Vector3.ZERO, Vector3(0.85, 0, 0.42))
		_place_model("res://assets/models/pachira_aquatica_01/pachira_aquatica_01.gltf", Vector3(-0.48, 0.0, -0.12), 0.3, Vector3(0, 120, 0), Vector3(0.85, 0, 0.42))

func _place_model(path: String, at: Vector3, target_height: float, extra_rot := Vector3.ZERO, max_footprint := Vector3.ZERO) -> void:
	var scene: PackedScene = load(path)
	if scene == null:
		push_warning("missing model: " + path)
		return
	var inst := scene.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED) # GEN_EDIT_STATE_MAIN AV-crashes exported (non-tools) builds: "Edit state is only for editors"
	# Deterministic measurement: accumulate transforms manually. The engine
	# has not updated global_transform yet at _ready time, so reading it
	# gives stale/identity values and produced 2.5-4.5x oversized decor.
	var acc: Array = [AABB()]
	_measure_world_aabb(inst, Transform3D.IDENTITY, acc)
	var aabb: AABB = acc[0]
	add_child(inst)
	inst.scale = Vector3.ONE
	inst.rotation = extra_rot
	var s := 1.0
	if aabb.size.y > 0.001:
		s = target_height / aabb.size.y
	if max_footprint.x > 0.0:
		s = minf(s, max_footprint.x / maxf(aabb.size.x, 0.001))
	if max_footprint.z > 0.0:
		s = minf(s, max_footprint.z / maxf(aabb.size.z, 0.001))
	inst.scale = Vector3(s, s, s)
	# Clamp position so the rotated+scaled footprint stays inside the glass.
	var ry := extra_rot.y
	var fx := (absf(cos(ry)) * aabb.size.x + absf(sin(ry)) * aabb.size.z) * s
	var fz := (absf(sin(ry)) * aabb.size.x + absf(cos(ry)) * aabb.size.z) * s
	var inner_x := TANK_W * 0.5 - GLASS_T
	var inner_z := TANK_D * 0.5 - GLASS_T
	# glTF meshes are NOT centered on the node origin; fold the rotated,
	# scaled AABB center offset into the clamp or it pokes through the glass.
	var c := (aabb.position + aabb.size * 0.5) * s
	var ox := c.x * cos(ry) + c.z * sin(ry)
	var oz := -c.x * sin(ry) + c.z * cos(ry)
	var lim_x := maxf(0.0, inner_x - fx * 0.5)
	var lim_z := maxf(0.0, inner_z - fz * 0.5)
	var px := clampf(at.x, -lim_x - ox, lim_x - ox)
	var pz := clampf(at.z, -lim_z - oz, lim_z - oz)
	inst.position = Vector3(px, -aabb.position.y * s, pz)
	# Aquatic plants get a subtle water-driven sway (node-level animation).
	if "pachira" in path:
		inst.set_script(load("res://scripts/plant_sway.gd"))

func _measure_world_aabb(n: Node, parent_xform: Transform3D, acc: Array) -> void:
	var xform := parent_xform
	if n is Node3D:
		xform = parent_xform * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh:
			var wa := xform * mi.mesh.get_aabb()
			var cur: AABB = acc[0]
			acc[0] = wa if cur.size == Vector3.ZERO else cur.merge(wa)
	for c in n.get_children():
		_measure_world_aabb(c, xform, acc)

# ---------------------------------------------------------------- water
func _build_water() -> void:
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/water.gdshader")
	_water_mat.set_shader_parameter("deep_color", Color(0.05, 0.22, 0.24, 1.0))
	_water_mat.set_shader_parameter("sky_tint", Color(0.3, 0.6, 0.58, 1.0))
	_water_mat.set_shader_parameter("wave_amp", 1.0)
	_water_mat.set_shader_parameter("mean_depth", WATER_Y - FLOOR_Y)
	# plane_size maps mesh UVs to world XZ metres (waves + ripples stay metric).
	var ps := Vector2(2.0 * INNER_HX, Z_FRONT - Z_BACK)
	if BOW:
		ps = Vector2(2.0 * INNER_HX, Z_FRONT + BOW_SAG - Z_BACK)
	_water_mat.set_shader_parameter("plane_size", ps)
	# Blender preview-only leakage/staining mask, applied Godot-side per spec.
	_water_mat.set_shader_parameter("leak_tex", load("res://assets/textures/fab/normalized/T_leakage_brush_2k.png"))
	_water_mat.set_shader_parameter("leak_fac", 0.18)

	if _iso_on("water"):
		var surface := MeshInstance3D.new()
		if BOW:
			surface.mesh = _make_bow_plan_mesh(INNER_HX, Z_BACK, Z_FRONT, BOW_SAG, 96, 32, ps.x, ps.y)
		else:
			var pm := PlaneMesh.new()
			pm.size = Vector2(TANK_W - 2.0 * GLASS_T, TANK_D - 2.0 * GLASS_T)
			pm.subdivide_width = 128
			pm.subdivide_depth = 64
			surface.mesh = pm
		surface.material_override = _water_mat
		surface.position = Vector3(0, WATER_Y, 0)
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(surface)

	# Water volume tint box (absorbs light with depth). For the bow proto the box
	# stops at the chord plane so it never pokes through the curved pane.
	if _iso_on("watervol"):
		var tint := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.0 * INNER_HX, WATER_Y - FLOOR_Y, Z_FRONT - Z_BACK)
		tint.mesh = bm
		var tm := StandardMaterial3D.new()
		tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tm.albedo_color = Color(0.1, 0.3, 0.3, 0.10)
		tm.roughness = 1.0
		tm.cull_mode = BaseMaterial3D.CULL_BACK
		tm.vertex_color_use_as_albedo = false
		tint.material_override = tm
		tint.position = Vector3(0, (WATER_Y + FLOOR_Y) * 0.5, (Z_BACK + Z_FRONT) * 0.5)
		tint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tint)

## Flat planar mesh with a circular-arc front edge (bow planform): Proto B's water
## surface and sand bed use it so contents fill the bow bulge pocket. UVs map to
## world XZ (uv = xz/plane_size + 0.5) so shader waves stay metric-continuous.
func _make_bow_plan_mesh(hx: float, z_back: float, z_chord: float, sagitta: float, arc_segs: int, depth_segs: int, plane_w: float, plane_d: float) -> ArrayMesh:
	var R := (hx * hx + sagitta * sagitta) / (2.0 * sagitta)
	var zc := z_chord + sagitta - R # circle centre in Z
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var stride := depth_segs + 1
	for i in arc_segs + 1:
		var x := lerpf(-hx, hx, float(i) / float(arc_segs))
		var zf := zc + sqrt(maxf(R * R - x * x, 0.0))
		for j in stride:
			var z := lerpf(z_back, zf, float(j) / float(depth_segs))
			verts.append(Vector3(x, 0.0, z))
			uvs.append(Vector2(x / plane_w + 0.5, z / plane_d + 0.5))
			norms.append(Vector3(0, 1, 0))
	for i in arc_segs:
		for j in depth_segs:
			var a := i * stride + j
			var b := (i + 1) * stride + j
			idx.append(a); idx.append(a + 1); idx.append(b)
			idx.append(a + 1); idx.append(b + 1); idx.append(b)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am

# ---------------------------------------------------------------- bubbles
# ---------------------------------------------------------------- bubbles
func _build_bubbles() -> void:
	if _iso_on("bubbles"):
		# Main stream: buoyant rise from an air stone, buoyancy-driven.
		var stream_air := CPUParticles3D.new()
		stream_air.position = Vector3(-0.15, FLOOR_Y + 0.02, -0.12)
		stream_air.amount = 48
		stream_air.lifetime = 2.2
		stream_air.preprocess = 2.0
		stream_air.emission_box_extents = Vector3(0.01, 0.005, 0.01)
		stream_air.direction = Vector3(0, 1, 0)
		stream_air.spread = 6.0
		stream_air.gravity = Vector3(0, 0.28, 0)
		stream_air.initial_velocity_min = 0.05
		stream_air.initial_velocity_max = 0.12
		stream_air.scale_amount_min = 0.7
		stream_air.scale_amount_max = 1.3
		var bm := SphereMesh.new()
		bm.radius = 0.003
		bm.height = 0.006
		bm.radial_segments = 8
		bm.rings = 6
		stream_air.mesh = bm
		stream_air.material_override = _bubble_material()
		add_child(stream_air)
		# Secondary micro-bubble stream near the rocks (finer, slower, denser).
		var micro := CPUParticles3D.new()
		micro.position = Vector3(0.28, FLOOR_Y + 0.03, -0.05)
		micro.amount = 36
		micro.lifetime = 3.0
		micro.preprocess = 2.5
		micro.emission_box_extents = Vector3(0.02, 0.004, 0.02)
		micro.direction = Vector3(0, 1, 0)
		micro.spread = 4.0
		micro.gravity = Vector3(0, 0.18, 0)
		micro.initial_velocity_min = 0.03
		micro.initial_velocity_max = 0.08
		micro.scale_amount_min = 0.35
		micro.scale_amount_max = 0.7
		var bm2 := SphereMesh.new()
		bm2.radius = 0.0016
		bm2.height = 0.0032
		bm2.radial_segments = 6
		bm2.rings = 5
		micro.mesh = bm2
		micro.material_override = _bubble_material()
		add_child(micro)
		print('[diag] bubble streams: main(48) + micro(36)')

func _bubble_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/bubble.gdshader")
	return m

# ---------------------------------------------------------------- suspended motes
# Restrained cloud of tiny motes drifting inside the water volume. This build's
# CPUParticles3D has no turbulence props, so drift = gentle gravity + damping.

func _build_motes() -> void:
	if not _iso_on("motes"):
		return
	var motes := CPUParticles3D.new()
	motes.amount = 64
	motes.lifetime = 18.0
	motes.preprocess = 14.0
	motes.emission_box_extents = Vector3(INNER_HX - 0.03, (WATER_Y - FLOOR_Y) * 0.5 - 0.03, (Z_FRONT - Z_BACK) * 0.5 - 0.03)
	motes.position = Vector3(0, (WATER_Y + FLOOR_Y) * 0.5, (Z_BACK + Z_FRONT) * 0.5)
	motes.direction = Vector3(0, 1, 0)
	motes.spread = 180.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.gravity = Vector3(0.0004, 0.0006, 0.0002) # terminal drift ~1 mm/s
	motes.damping_min = 0.5
	motes.damping_max = 0.5
	motes.initial_velocity_min = 0.0
	motes.initial_velocity_max = 0.004
	motes.scale_amount_min = 0.6
	motes.scale_amount_max = 1.8
	var bm := SphereMesh.new()
	bm.radius = 0.0009
	bm.height = 0.0018
	bm.radial_segments = 6
	bm.rings = 4
	motes.mesh = bm
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.82, 0.88, 0.85, 0.4)
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.roughness = 0.9
	motes.material_override = mm
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)
	print('[diag] suspended motes: 64')

# ---------------------------------------------------------------- wake ripples
# Owns the shared ripple array: prunes dead ripples, injects bubble-pop
# ripples, uploads the packed field to the water shader, feeds the duck clock.
func _update_wake() -> void:
	WakeScript.prune(_ripples, _t)
	if _t >= _bubble_wake_next:
		_bubble_wake_next = _t + randf_range(0.3, 1.1)
		if randf() < 0.65:
			WakeScript.add(_ripples, -0.15 + randf_range(-0.02, 0.02), -0.12 + randf_range(-0.02, 0.02), _t, randf_range(0.4, 0.9))
		else:
			WakeScript.add(_ripples, 0.28 + randf_range(-0.02, 0.02), -0.05 + randf_range(-0.02, 0.02), _t, randf_range(0.3, 0.6))
	if _water_mat:
		_water_mat.set_shader_parameter("ripples", WakeScript.pack(_ripples))
		_water_mat.set_shader_parameter("wake_t", _t)
	if _duck:
		_duck.wake_t = _t

# ---------------------------------------------------------------- rubber duck
func _build_duck() -> void:
	var duck := Node3D.new()
	duck.set_script(load("res://scripts/duck.gd"))
	duck.water_y = WATER_Y
	duck.bounds_x = TANK_W * 0.5 - 0.06
	duck.bounds_z = TANK_D * 0.5 - 0.06
	duck.set("ripples", _ripples)
	_duck = duck
	add_child(duck)
	print("[diag] rubber duck afloat")

# ---------------------------------------------------------------- lights
func _build_light_rig() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-55, -30, 0)
	_sun.light_energy = 1.6
	_sun.light_color = Color(1.0, 0.95, 0.85)
	_sun.shadow_enabled = true
	add_child(_sun)

	# Fill light retuned to complement the aquarium LED rig as main light source:
	# low neutral lift only — the rig drives color/level, this just lifts the floor.
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, WATER_Y + 0.25, 0)
	fill.light_color = Color(0.75, 0.85, 1.0)
	fill.light_energy = 0.18
	add_child(fill)

# ---------------------------------------------------------------- camera
func _build_cameras() -> void:
	# Single unified free-fly camera (scripts/fly_camera.gd): wheel dolly-zoom,
	# WASD adaptive fly, RMB look, MMB pan, double-click focus, R reset.
	_cam = Camera3D.new()
	_cam.set_script(FlyCameraScript)
	_cam.far = 150.0
	_cam.current = true
	add_child(_cam)
	# Per-proto default pose: straight-on front, tank fills frame width.
	var mid := (FLOOR_Y + WALL_TOP) * 0.5
	_cam.set_pose(Vector3(0, mid, 0), 0.0, 0.0, 0.75 if BOW else 0.70)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE:
			_toggle_pause()
			return
		if _paused:
			return
		elif k.keycode == KEY_F12:
			_take_screenshot("f12")
		elif k.keycode == KEY_TAB:
			_cycle_cam()
		elif k.keycode == KEY_LEFT or k.keycode == KEY_RIGHT:
			_cycle_fish(k.keycode == KEY_RIGHT)

## ESC pause: freeze the simulation, stop 3D GPU rendering and show the
## VHS tape overlay (frozen frame + scanline logo). ESC again resumes.
func _toggle_pause() -> void:
	if not _paused:
		_paused = true
		print("[pause] paused=true")
		var vp_tex := get_viewport().get_texture()
		var img: Image = vp_tex.get_image() if vp_tex != null else null
		if img != null:
			var frozen := ImageTexture.create_from_image(img)
			if _pause_overlay == null:
				_pause_overlay = load("res://scripts/pause_overlay.gd").new()
				add_child(_pause_overlay)
			_pause_overlay.call("show_frame", frozen)
		_cam.current = false # stop GPU work on the 3D scene while paused
		get_tree().paused = true
	else:
		_paused = false
		print("[pause] paused=false")
		if _pause_overlay:
			_pause_overlay.call("hide_frame")
		_cam.current = true
		get_tree().paused = false

## Injects a real ESC press into the input pipeline so the pause self-test
## exercises the same code path a physical keypress takes.
func _inject_esc() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	Input.parse_input_event(ev)

## Duck-cam: lock the free-fly focus onto the rubber duck (C toggles).
## Any WASD/Space/Shift input releases it again (handled inside fly_camera.gd).
func _toggle_duck_cam() -> void:
	if _duck == null:
		return
	if _cam.is_following():
		_cam.clear_follow_target()
	else:
		_cam.set_follow_target(_duck)

## Fish-cam: lock the focus onto one fish (F toggles, starts on a random fish).
## Same ruleset as duck-cam: WASD/Space/Shift releases, R resets.
func _toggle_fish_cam() -> void:
	if _fish.is_empty():
		return
	if _cam.is_following():
		_cam.clear_follow_target()
	else:
		_cam.set_follow_target(_fish[randi() % _fish.size()], 0.06)

## Arrow left/right: step to the previous/next fish while fish-cam is active
## (activates it on a random fish otherwise).
func _cycle_fish(forward: bool) -> void:
	if _fish.is_empty():
		return
	var idx := _fish.find(_cam.get_follow_target())
	if idx < 0:
		idx = randi() % _fish.size()
	else:
		idx = (idx + (1 if forward else -1) + _fish.size()) % _fish.size()
	_cam.set_follow_target(_fish[idx], 0.06)

## Unified camera cycle (single Tab key): free -> duck-cam -> fish-cam -> free.
## Mode is derived live from the camera's follow target, so WASD-release back to
## free (inside fly_camera.gd) never desyncs the cycle. Transitions reuse the
## rig's eased focus/distance lerp, so switching is seamless (no snap).
func _cycle_cam() -> void:
	var following: Node3D = _cam.get_follow_target()
	if following == null:
		# FREE -> DUCK (falls back to FISH when the duck layer is disabled)
		if _duck != null:
			_cam.set_follow_target(_duck)
		elif not _fish.is_empty():
			_fish_idx = randi() % _fish.size()
			_cam.set_follow_target(_fish[_fish_idx])
	elif following == _duck:
		# DUCK -> FISH
		if _fish.is_empty():
			_cam.clear_follow_target()
		else:
			_fish_idx = (_fish_idx + 1) % _fish.size() if _fish_idx >= 0 else randi() % _fish.size()
			_cam.set_follow_target(_fish[_fish_idx])
	else:
		# FISH -> FREE
		_cam.clear_follow_target()
		_fish_idx = -1
# ---------------------------------------------------------------- fish
# Species params from kintzo/aquarium-fish-closeup (shared/species_parameters.json):
# lengths are real-world mm; cruise/max in m/s; drag = linear decay per s;
# depth_frac: 0 = surface, 1 = bed. Counts are ours, tuned for perf.
const FISH_SCALE := 1.25          # all fish 25% larger than the species table's real-world lengths
const SPECIES := [
	{"name": "cardinal_tetra", "count": 4, "glb": "res://assets/fish/cardinal_tetra.glb", "length_m": 0.043, "cruise": 0.09, "max_spd": 0.36, "drag": 2.4, "tail_hz": 4.5, "depth_frac": 0.47},
	{"name": "panda_corydoras", "count": 2, "glb": "res://assets/fish/panda_corydoras.glb", "length_m": 0.0546, "cruise": 0.056, "max_spd": 0.3, "drag": 4.0, "tail_hz": 3.8, "depth_frac": 0.91},
	{"name": "platy", "count": 2, "glb": "res://assets/fish/platy.glb", "length_m": 0.0591, "cruise": 0.076, "max_spd": 0.28, "drag": 2.8, "tail_hz": 3.1, "depth_frac": 0.48},
	{"name": "guppy", "count": 1, "glb": "res://assets/fish/guppy.glb", "length_m": 0.0441, "cruise": 0.065, "max_spd": 0.24, "drag": 3.0, "tail_hz": 3.3, "depth_frac": 0.32},
	{"name": "honey_gourami", "count": 1, "glb": "res://assets/fish/honey_gourami.glb", "length_m": 0.0549, "cruise": 0.042, "max_spd": 0.19, "drag": 3.6, "tail_hz": 1.8, "depth_frac": 0.28},
]

func _spawn_fish() -> void:
	for sp in SPECIES:
		for i in int(sp["count"]):
			var f := Node3D.new()
			f.set_script(load("res://scripts/fish.gd"))
			var s := float(sp["length_m"]) * FISH_SCALE   # all fish 25% larger
			f.position = Vector3(
				randf_range(-TANK_W * 0.35, TANK_W * 0.35),
				randf_range(FLOOR_Y + s * 2.0, WATER_Y - s * 2.0),
				randf_range(Z_BACK, Z_FRONT))
			f.set("TANK_W", TANK_W)
			f.set("TANK_D", TANK_D)
			f.set("GLASS_T", GLASS_T)
			f.set("WATER_Y", WATER_Y)
			f.set("species", sp)
			add_child(f)
			_fish.append(f)

# ---------------------------------------------------------------- screenshots
func _take_screenshot(tag: String) -> void:
	# Defer one frame so the rendered frame is complete
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	# res:// is read-only in exported builds -> use user:// there directly
	# (probing res:// in an export makes the engine log ERROR lines to stderr)
	var dir := ""
	if OS.has_feature("standalone"):
		dir = "user://screenshots"
		DirAccess.make_dir_recursive_absolute(dir)
	else:
		dir = "res://screenshots"
		if DirAccess.make_dir_recursive_absolute(dir) != OK:
			dir = "user://screenshots"
			DirAccess.make_dir_recursive_absolute(dir)
	var path := "%s/%s.png" % [dir, tag]
	var err := img.save_png(path)
	if err != OK:
		push_error("screenshot save failed (%d): %s" % [err, path])
		return
	print("screenshot: ", path)

# ---------------------------------------------------------------- main loop
func _process(delta: float) -> void:
	if _quitting:
		return
	_t += delta
	if _paused and not _pause_test:
		return
	if _pause_test:
		_pt += delta
		if _pt > 1.0 and _pt_stage == 0:
			_pt_stage = 1
			_inject_esc()
		elif _pt > 2.2 and _pt_stage == 1:
			_pt_stage = 2
			_take_screenshot("paused")
		elif _pt > 3.0 and _pt_stage == 2:
			_pt_stage = 3
			_inject_esc()
		elif _pt > 3.6 and _pt_stage == 3:
			_quit_app()
	if _shot_view != "":
		_shot_timer += delta
		if _shot_timer > 2.5 and _shot_stage == 0:
			# Let the school settle, then engage the requested view.
			_shot_stage = 1
			if _shot_view == "duck":
				_toggle_duck_cam()
			elif _shot_view == "fish":
				_toggle_fish_cam()
		elif _shot_timer > 3.5 and _shot_stage == 1:
			_shot_stage = 2
			_sv_done = true
			_take_screenshot("view_" + _shot_view)
		elif _shot_timer > 4.5 and _shot_stage == 2:
			_quit_app()
	_update_wake()
	if _auto_shot:
		_fps_frames += 1
		_fps_time += delta
	if _auto_shot:
		_shot_timer += delta
		if _shot_timer > 2.0 and _shot_stage == 0:
			_shot_stage = 1
			_take_screenshot("orbit_01")
		elif _shot_timer > 4.0 and _shot_stage == 1:
			_shot_stage = 2
			_cam.set_pose(Vector3(0.3, WATER_Y - 0.12, 0.0), 137.5, -16.0, 0.05)
			_take_screenshot("underwater_01")
		elif _shot_timer > 6.0 and _shot_stage == 2:
			_shot_stage = 3
			_cam.set_pose(Vector3(0, (FLOOR_Y + WALL_TOP) * 0.5, 0), 34.4, -28.0, 1.6)
			_take_screenshot("orbit_02")
			if _lights:
				_lights.call("set_moonlight", true)   # begin crossfade to night mode
		elif _shot_timer > 7.5 and _shot_stage == 3:
			_shot_stage = 4
			# Night fade (delta*1.5) has settled by now; capture the night frame.
			_take_screenshot("moonlight_01")
		elif _shot_timer > 9.0:
			if _fps_time > 0.0:
				print('[perf] avg fps over %.1fs: %.1f' % [_fps_time, _fps_frames / _fps_time])
			_quit_app()

# ---------------------------------------------------------------- tech demo rig
func _build_aquarium_lights() -> void:
	_lights = Node3D.new()
	_lights.name = "AquariumLights"
	_lights.set_script(load("res://scripts/aquarium_lights.gd"))
	_lights.set("glb_root", _glb)   # anchor scan happens in the rig's _ready
	add_child(_lights)
	# Couple the main light source into every related asset.
	_lights.call("register_water", _water_mat)
	_lights.call("register_sand", _sand_mat)
	_lights.call("register_env", _env)

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.set_script(load("res://scripts/tech_ui.gd"))
	_ui.call("setup", _env, _lights)
	add_child(_ui)
	# Toggleable performance overlay (P key), top-right; hidden by default.
	_perf_overlay = load("res://scripts/perf_overlay.gd").new()
	add_child(_perf_overlay)

func _iso_on(what: String) -> bool:
	var any_include := false
	var excluded := false
	var included := false
	for e in _iso:
		var s := String(e)
		if s.begins_with("!"):
			if s.substr(1) == what:
				excluded = true
		else:
			any_include = true
			if s == what:
				included = true
	if excluded:
		return false
	if any_include:
		return included
	return true

# ---------------------------------------------------------------- diagnostics
func _diag_report() -> void:
	if _cam:
		print('[diag] active cam world=', _cam.global_transform.origin, ' fov=', _cam.fov, ' near=', _cam.near, ' far=', _cam.far)
	var counts := {}
	for c in get_children():
		var cls := c.get_class()
		counts[cls] = int(counts.get(cls, 0)) + 1
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh:
				var wa := mi.global_transform * mi.mesh.get_aabb()
				print('[diag]   mesh child "', c.name, '" size=', wa.size, ' center=', wa.position + wa.size * 0.5)
		elif c is Node3D:
			var acc: Array = [AABB()]
			_union_aabb(c, acc)
			var u: AABB = acc[0]
			if u.size != Vector3.ZERO:
				print('[diag]   subtree "', c.name, '" size=', u.size, ' center=', u.position + u.size * 0.5)
	print('[diag] direct children: ', counts)

func _union_aabb(n: Node, acc: Array) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh:
				var wa := mi.global_transform * mi.mesh.get_aabb()
				var cur: AABB = acc[0]
				acc[0] = wa if cur.size == Vector3.ZERO else cur.merge(wa)
		_union_aabb(c, acc)

# Graceful shutdown: release audio refs during live processing (not tree teardown)
# so the audio driver stops playback before ObjectDB teardown — avoids the flaky
# "2 ObjectDB instances were leaked at exit" warning.
func _quit_app() -> void:
	if _quitting:
		return
	_quitting = true
	var a := get_node_or_null("/root/Audio")
	if a and a.has_method("shutdown"):
		a.call("shutdown")
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(0)
