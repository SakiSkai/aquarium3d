extends Node3D
## A ~12 cm rubber-duck model (Duck3D_AstraLight/Lagoon.glb) floating on the
## tank surface. Motion model:
##   - slow eased target-seeking drift with occasional idle pauses
##   - spring-damper buoyancy: the hull chases the analytic water-surface
##     height (low-frequency field + wake ripples) sampled on the SAME clock
##     the water shader shades (wake_t == main._t), so bob/tilt are in phase
##     with the visible surface instead of fighting it
##   - low-pass filtered pitch/roll tracking the surface gradient
## Nose faces -Z (same convention as fish.gd). Click -> quack + squish + ripple.

var water_y := 0.54
var bounds_x := 0.5
var bounds_z := 0.18

# --- body calibration -----------------------------------------------------
const TARGET_WIDTH := 0.15       # desired hull width in metres (was ~0.05)
# --- motion constants (subtle, aquarium-realistic) ---------------------------
const WATERLINE_FRAC := 0.15     # fraction of model height kept BELOW water — duck rides high
                                 # (model includes its own float ring; ring
                                 #  straddles the waterline like real buoy)
const YAW_OFFSET := PI           # model faces +Z; nose must face -Z (travel)
const SPEED := 0.035             # drift speed, m/s (slow)
const YAW_LERP := 0.6
const BOB_OMEGA := 6.0           # buoyancy spring, rad/s (period ~1 s)
const BOB_DAMP := 5.0            # damping (critical would be 2*omega = 12)
const BOB_SCALE := 0.6           # base-wave bob amplitude trim (~+-2 mm peak)
const BOB_CLAMP := 0.008         # hard limit on |y - water_y|, m
const TILT_MAX := 0.06           # rad, ~3.4 deg
const TILT_RATE := 10.0          # exponential low-pass rate, 1/s (~1.6 Hz)

var _t := 0.0
var _pos := Vector3.ZERO
var _y := 0.54                  # current absolute hull height (spring state)
var _vy := 0.0
var _target := Vector3.ZERO
var _heading := 0.0
var _pitch := 0.0
var _roll := 0.0
var _speed_scale := 0.0         # eased 0..1 thrust
var _pause := 0.0               # idle-pause countdown
var _squish := 0.0
var _wake_timer := 0.0
## Shared ripple array (set by main.gd before entering the tree) + shared clock.
var ripples: Array = []
var wake_t := 0.0
const WakeScript := preload("res://scripts/wake.gd")

func _ready() -> void:
	_build_body()
	_build_clicker()
	_pos = Vector3(randf_range(-bounds_x, bounds_x), water_y, randf_range(-bounds_z, bounds_z))
	_y = water_y
	_new_target()

func _new_target() -> void:
	_target = Vector3(randf_range(-bounds_x, bounds_x), water_y, randf_range(-bounds_z, bounds_z))

func _process(delta: float) -> void:
	_t += delta
	# --- horizontal drift: eased thrust + occasional idle pauses -------------
	if _pause > 0.0:
		_pause -= delta
		_speed_scale = maxf(0.0, _speed_scale - delta * 0.8)
	else:
		_speed_scale = minf(1.0, _speed_scale + delta * 0.25)
	var to := _target - _pos
	to.y = 0.0
	var dist := to.length()
	if dist < 0.03:
		_new_target()
		if randf() < 0.35:
			_pause = randf_range(2.0, 6.0)
	else:
		var desired := to / dist
		_pos += desired * SPEED * _speed_scale * delta
		# slowly turn the nose (-Z) toward travel direction
		var want := atan2(-desired.x, -desired.z)
		_heading = lerp_angle(_heading, want, clampf(YAW_LERP * delta, 0.0, 1.0))
		# drifting hull disturbs the surface: inject a small wake ripple
		_wake_timer += delta * _speed_scale
		if _wake_timer > 0.35:
			_wake_timer = 0.0
			WakeScript.add(ripples, _pos.x, _pos.z, wake_t, 1.2)
	# --- buoyancy: spring-damper chases the local surface height ------------
	var wp := Vector2(_pos.x, _pos.z)
	var target_y := water_y + _surface_height(wp, wake_t, ripples)
	var accel := (target_y - _y) * BOB_OMEGA * BOB_OMEGA - BOB_DAMP * _vy
	_vy += accel * delta
	_y += _vy * delta
	_y = clampf(_y, water_y - BOB_CLAMP, water_y + BOB_CLAMP)
	# --- tilt: low-passed surface-gradient tracking --------------------------
	var grad := _surface_gradient(wp, wake_t, ripples)
	_pitch = _lowpass(_pitch, clampf(-grad.x * 0.6, -TILT_MAX, TILT_MAX), delta)
	_roll = _lowpass(_roll, clampf(grad.y * 0.6, -TILT_MAX, TILT_MAX), delta)
	position = Vector3(_pos.x, _y, _pos.z)
	rotation = Vector3(_pitch, _heading + YAW_OFFSET, _roll)
	# quack squash pulse decays
	_squish = maxf(0.0, _squish - delta * 2.0)
	scale = Vector3(1.0 + _squish * 0.6, 1.0 - _squish, 1.0 + _squish * 0.6)

static func _lowpass(cur: float, want: float, delta: float) -> float:
	return cur + (want - cur) * (1.0 - exp(-delta * TILT_RATE))

## Local water-surface height at world point p on the shared clock (wake_t):
## only the LOW-frequency base waves (the 128x64 plane cannot represent the
## high-frequency components geometrically) + live wake ripples. Raw wake units
## are converted with the same 0.0035 scale the shader uses.
static func _surface_height(p: Vector2, t: float, ripples: Array) -> float:
	var h := 0.0
	h += sin(p.x * 21.0 + t * 1.9) * 0.35
	h += sin(p.y * 33.0 - t * 2.4) * 0.25
	h += sin((p.x + p.y) * 13.0 + t * 1.2) * 0.45
	return h * 0.0035 * BOB_SCALE + WakeScript.height_at(p, t, ripples) * 0.0035

static func _surface_gradient(p: Vector2, t: float, ripples: Array) -> Vector2:
	var e := 0.004
	var hx := _surface_height(p + Vector2(e, 0), t, ripples) - _surface_height(p - Vector2(e, 0), t, ripples)
	var hy := _surface_height(p + Vector2(0, e), t, ripples) - _surface_height(p - Vector2(0, e), t, ripples)
	return Vector2(hx, hy) / (2.0 * e)

# ---------------------------------------------------------------- body

func _build_body() -> void:
	var scene: PackedScene = load("res://Duck3D_AstraLight/Lagoon.glb")
	if scene == null:
		push_warning("Lagoon.glb missing; using procedural fallback duck")
		_build_procedural_body()
		return
	var inst := scene.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED) # MAIN state AV-crashes exported builds
	# Deterministic measurement (global transforms are stale at _ready time).
	var acc: Array = [AABB()]
	_measure_world_aabb(inst, Transform3D.IDENTITY, acc)
	var bb: AABB = acc[0]
	# (do NOT queue_free this instance — it is the body, reused below)
	if bb.size == Vector3.ZERO:
		push_warning("Lagoon.glb has no geometry; using procedural fallback duck")
		_build_procedural_body()
		return
	var span := maxf(bb.size.x, bb.size.z)
	var s := TARGET_WIDTH / maxf(span, 0.001)
	var wrapper := Node3D.new()
	wrapper.scale = Vector3(s, s, s)
	# Centre the hull in plan (so yaw spins it about its own middle) and sink
	# it so the waterline crosses the model at WATERLINE_FRAC of its height.
	var cx := (bb.position.x + bb.size.x * 0.5)
	var cz := (bb.position.z + bb.size.z * 0.5)
	wrapper.position = Vector3(-s * cx, -s * bb.position.y - WATERLINE_FRAC * s * bb.size.y, -s * cz)
	wrapper.add_child(inst)
	add_child(wrapper)

func _measure_world_aabb(n: Node, xform: Transform3D, acc: Array) -> void:
	var t := xform
	if n is Node3D:
		t = xform * _local(n)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh:
			var b := _xform_aabb(mi.get_aabb(), t)
			if (acc[0] as AABB).size == Vector3.ZERO:
				acc[0] = b
			else:
				acc[0] = (acc[0] as AABB).merge(b)
	for c in n.get_children():
		_measure_world_aabb(c, t, acc)

func _local(n: Node) -> Transform3D:
	var p := n as Node3D
	return Transform3D(p.basis, p.position)

func _xform_aabb(b: AABB, xform: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	for corner in [b.position, b.position + Vector3(b.size.x, 0, 0), b.position + Vector3(0, b.size.y, 0), b.position + Vector3(0, 0, b.size.z), b.end, b.position + Vector3(b.size.x, b.size.y, 0), b.position + Vector3(b.size.x, 0, b.size.z), b.position + Vector3(0, b.size.y, b.size.z)]:
		var p: Vector3 = xform * corner
		if first:
			out = AABB(p, Vector3.ZERO)
			first = false
		else:
			out = out.merge(AABB(p, Vector3.ZERO))
	return out

func _build_procedural_body() -> void:
	var yellow := _mat(Color(1.0, 0.82, 0.10), 0.25)
	var orange := _mat(Color(1.0, 0.45, 0.05), 0.30)
	var black := _mat(Color(0.02, 0.02, 0.02), 0.10)
	# body: ellipsoid, lower half sits below the waterline
	_add_sphere(yellow, 0.020, Vector3(1.0, 0.85, 1.30), Vector3(0, 0.010, 0))
	# head
	_add_sphere(yellow, 0.0105, Vector3.ONE, Vector3(0, 0.030, -0.016))
	# beak
	_add_box(orange, Vector3(0.011, 0.004, 0.009), Vector3(0, 0.027, -0.028))
	# eyes
	_add_sphere(black, 0.0018, Vector3.ONE, Vector3(0.0065, 0.032, -0.0225))
	_add_sphere(black, 0.0018, Vector3.ONE, Vector3(-0.0065, 0.032, -0.0225))

func _build_clicker() -> void:
	# click the duck -> quack + squish bounce
	var area := Area3D.new()
	var col := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.11
	col.shape = shape
	area.add_child(col)
	area.input_event.connect(_on_duck_clicked)
	add_child(area)

func _on_duck_clicked(_cam: Node3D, event: InputEvent, _pos: Vector3, _nrm: Vector3, _idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Audio.quack()
		_squish = 0.35
		WakeScript.add(ripples, _pos.x, _pos.z, wake_t, 3.5)

func _mat(col: Color, rough: float) -> ShaderMaterial:
	# Custom PVC skin: caustic projection + wet sheen (shaders/duck.gdshader).
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/duck.gdshader")
	m.set_shader_parameter("albedo", col)
	m.set_shader_parameter("roughness", rough)
	# Eyes stay plain: no caustic speckle on near-black spheres.
	if col.v > 0.9 and col.g < 0.1:
		m.set_shader_parameter("caustic_strength", 0.0)
	return m

func _add_sphere(mat: Material, r: float, scl: Vector3, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 16
	sm.rings = 12
	mi.mesh = sm
	mi.material_override = mat
	mi.scale = scl
	mi.position = at
	add_child(mi)

func _add_box(mat: Material, size_v: Vector3, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size_v
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	add_child(mi)