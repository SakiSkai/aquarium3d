extends Node3D
## Orchestrator: builds the whole aquarium procedurally at runtime.

const TANK_W := 1.2          # outer X
const TANK_D := 0.5          # outer Z
const TANK_H := 0.6          # glass height
const GLASS_T := 0.012
const WATER_Y := 0.54        # water surface height

var _env: Environment
var _sun: DirectionalLight3D
var _cam: Camera3D
var _auto_shot := false
var _shot_timer := 0.0
var _shot_stage := 0
var _t := 0.0
var _fps_frames := 0
var _fps_time := 0.0
var _fish: Array = []
var _water_mat: ShaderMaterial
var _sand_mat: ShaderMaterial
var _glass_mat: ShaderMaterial
var _rgb: Node3D
var _rt := false
var _we: WorldEnvironment
var _ui: CanvasLayer
var _iso: Array = []
const WakeScript := preload("res://scripts/wake.gd")
const FlyCameraScript := preload("res://scripts/fly_camera.gd")
var _ripples: Array = []      # shared by reference with duck.gd
var _duck: Node3D
var _bubble_wake_next := 0.5  # next bubble-pop ripple time (main._t timebase)
var _paused := false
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
	var _all_args := OS.get_cmdline_user_args() + OS.get_cmdline_args()
	for a in _all_args:
		if a.begins_with("--shot-view="):
			_shot_view = a.substr(12)
	if _shot_view != "":
		print("[diag] shot-view harness: ", _shot_view)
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
		_build_rgb()
	_build_cameras()
	_build_ui()
	if _iso_on("fish"):
		_spawn_fish()
	print('[diag] fish spawned: ' + str(_fish.size()))
	_diag_report()
	set_process(true)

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
	_env.glow_intensity = 0.25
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
		dm.set_shader_parameter("env_tex", load("res://assets/hdris/ansteys_beach_evening_2k.hdr"))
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
	_glass_mat = ShaderMaterial.new()
	_glass_mat.shader = load("res://shaders/glass.gdshader")
	_glass_mat.set_shader_parameter("tint", Color(0.85, 0.95, 0.93, 1.0))
	_glass_mat.set_shader_parameter("absorption", Color(0.35, 0.62, 0.55, 1.0))

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.08, 0.08, 0.09)
	frame_mat.roughness = 0.55
	frame_mat.metallic = 0.0

	# Glass panels: bottom + 4 sides (front/back/left/right), open top.
	var panels := [
		# [size, position]
		[Vector3(TANK_W, GLASS_T, TANK_D), Vector3(0, GLASS_T * 0.5, 0)],                       # bottom
		[Vector3(TANK_W, TANK_H, GLASS_T), Vector3(0, TANK_H * 0.5, -TANK_D * 0.5 + GLASS_T * 0.5)], # front
		[Vector3(TANK_W, TANK_H, GLASS_T), Vector3(0, TANK_H * 0.5, TANK_D * 0.5 - GLASS_T * 0.5)],  # back
		[Vector3(GLASS_T, TANK_H, TANK_D - 2.0 * GLASS_T), Vector3(-TANK_W * 0.5 + GLASS_T * 0.5, TANK_H * 0.5, 0)], # left
		[Vector3(GLASS_T, TANK_H, TANK_D - 2.0 * GLASS_T), Vector3(TANK_W * 0.5 - GLASS_T * 0.5, TANK_H * 0.5, 0)], # right
	]
	if _iso_on("glass"):
		for p in panels:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = p[0]
			mi.mesh = bm
			mi.position = p[1]
			mi.material_override = _glass_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)

	# Silicone seam frame: thin black edges along vertical corners + top rim
	var rim_mat := frame_mat
	var edges: Array = []
	var hx := TANK_W * 0.5
	var hz := TANK_D * 0.5
	var e := 0.014
	# vertical corners
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			edges.append([Vector3(e, TANK_H, e), Vector3(sx * (hx - e * 0.5), TANK_H * 0.5, sz * (hz - e * 0.5))])
	# top rim
	edges.append([Vector3(TANK_W + e, e, e), Vector3(0, TANK_H, -hz)])
	edges.append([Vector3(TANK_W + e, e, e), Vector3(0, TANK_H, hz)])
	edges.append([Vector3(e, e, TANK_D + e), Vector3(-hx, TANK_H, 0)])
	edges.append([Vector3(e, e, TANK_D + e), Vector3(hx, TANK_H, 0)])
	for ed in edges:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = ed[0]
		mi.mesh = bm
		mi.position = ed[1]
		mi.material_override = rim_mat
		add_child(mi)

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
		var sm := PlaneMesh.new()
		sm.size = Vector2(TANK_W - 2.0 * GLASS_T, TANK_D - 2.0 * GLASS_T)
		sm.subdivide_width = 96
		sm.subdivide_depth = 48
		sand.mesh = sm
		sand.material_override = _sand_mat
		sand.position = Vector3(0, GLASS_T + 0.001, 0)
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

	if _iso_on("water"):
		var surface := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(TANK_W - 2.0 * GLASS_T, TANK_D - 2.0 * GLASS_T)
		pm.subdivide_width = 128
		pm.subdivide_depth = 64
		surface.mesh = pm
		surface.material_override = _water_mat
		surface.position = Vector3(0, WATER_Y, 0)
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(surface)

	# Water volume tint box (absorbs light with depth)
	if _iso_on("watervol"):
		var tint := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(TANK_W - 2.0 * GLASS_T, WATER_Y - GLASS_T, TANK_D - 2.0 * GLASS_T)
		tint.mesh = bm
		var tm := StandardMaterial3D.new()
		tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		tm.albedo_color = Color(0.1, 0.3, 0.3, 0.10)
		tm.roughness = 1.0
		tm.cull_mode = BaseMaterial3D.CULL_BACK
		tm.vertex_color_use_as_albedo = false
		tint.material_override = tm
		tint.position = Vector3(0, (WATER_Y + GLASS_T) * 0.5, 0)
		tint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tint)

# ---------------------------------------------------------------- bubbles
# ---------------------------------------------------------------- bubbles
func _build_bubbles() -> void:
	if _iso_on("bubbles"):
		# Main stream: buoyant rise from an air stone, buoyancy-driven.
		var stream_air := CPUParticles3D.new()
		stream_air.position = Vector3(-0.15, GLASS_T + 0.02, -0.12)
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
		micro.position = Vector3(0.28, GLASS_T + 0.03, -0.05)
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
	motes.emission_box_extents = Vector3(TANK_W * 0.5 - GLASS_T - 0.03, (WATER_Y - GLASS_T) * 0.5 - 0.03, TANK_D * 0.5 - GLASS_T - 0.03)
	motes.position = Vector3(0, (WATER_Y + GLASS_T) * 0.5, 0)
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

	var fill := OmniLight3D.new()
	fill.position = Vector3(0, WATER_Y + 0.25, 0)
	fill.light_color = Color(0.6, 0.8, 0.9)
	fill.light_energy = 0.4
	add_child(fill)

# ---------------------------------------------------------------- camera
func _build_cameras() -> void:
	# Single unified free-fly camera (scripts/fly_camera.gd): wheel dolly-zoom,
	# WASD adaptive fly, RMB/LMB look, MMB pan, double-click focus, R reset.
	_cam = Camera3D.new()
	_cam.set_script(FlyCameraScript)
	_cam.far = 150.0
	_cam.current = true
	add_child(_cam)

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
		elif k.keycode == KEY_C:
			_toggle_duck_cam()
		elif k.keycode == KEY_F:
			_toggle_fish_cam()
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

# ---------------------------------------------------------------- fish
# Species params from kintzo/aquarium-fish-closeup (shared/species_parameters.json):
# lengths are real-world mm; cruise/max in m/s; drag = linear decay per s;
# depth_frac: 0 = surface, 1 = bed. Counts are ours, tuned for perf.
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
			var s := float(sp["length_m"])
			f.position = Vector3(
				randf_range(-TANK_W * 0.35, TANK_W * 0.35),
				randf_range(GLASS_T + s * 2.0, WATER_Y - s * 2.0),
				randf_range(-TANK_D * 0.3, TANK_D * 0.3))
			f.set("species", sp)
			add_child(f)
			_fish.append(f)

# ---------------------------------------------------------------- screenshots
func _take_screenshot(tag: String) -> void:
	# Defer one frame so the rendered frame is complete
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	# res:// is read-only in exported builds -> fall back to user://
	var dir := "res://screenshots"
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
			get_tree().quit(0)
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
			get_tree().quit(0)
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
			_cam.set_pose(Vector3(0, 0.3, 0), 34.4, -28.0, 1.6)
			_take_screenshot("orbit_02")
		elif _shot_timer > 7.5:
			if _fps_time > 0.0:
				print('[perf] avg fps over %.1fs: %.1f' % [_fps_time, _fps_frames / _fps_time])
			get_tree().quit(0)

# ---------------------------------------------------------------- tech demo rig
func _build_rgb() -> void:
	_rgb = Node3D.new()
	_rgb.set_script(load("res://scripts/rgb_lights.gd"))
	add_child(_rgb)

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.set_script(load("res://scripts/tech_ui.gd"))
	_ui.call("setup", _env, _rgb)
	add_child(_ui)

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
