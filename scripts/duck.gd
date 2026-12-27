extends Node3D
## A small plastic rubber duck that drifts slowly and randomly on the
## water surface of the tank. main.gd sets water_y / bounds_x / bounds_z
## before adding to the tree. Nose faces -Z (same convention as fish.gd).
## Click the duck -> procedural quack + squish bounce.

var water_y := 0.54
var bounds_x := 0.5
var bounds_z := 0.18

const SPEED := 0.035          # drift speed, m/s (slow)
const YAW_LERP := 0.6

var _t := 0.0
var _pos := Vector3.ZERO
var _target := Vector3.ZERO
var _heading := 0.0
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
	_new_target()

func _new_target() -> void:
	_target = Vector3(randf_range(-bounds_x, bounds_x), water_y, randf_range(-bounds_z, bounds_z))

func _process(delta: float) -> void:
	_t += delta
	var to := _target - _pos
	to.y = 0.0
	var dist := to.length()
	if dist < 0.03:
		_new_target()
	else:
		var desired := to / dist
		_pos += desired * SPEED * delta
		# slowly turn the nose (-Z) toward travel direction
		var want := atan2(-desired.x, -desired.z)
		_heading = lerp_angle(_heading, want, clampf(YAW_LERP * delta, 0.0, 1.0))
		# drifting hull disturbs the surface: inject a small wake ripple
		_wake_timer += delta
		if _wake_timer > 0.35:
			_wake_timer = 0.0
			WakeScript.add(ripples, _pos.x, _pos.z, wake_t, 1.2)
	# Buoyancy: the duck rides the SAME ripple field the water shader draws,
	# so it bobs, pitches and rolls in response to actual surface movement.
	var wp := Vector2(_pos.x, _pos.z)
	var wave_h := _wave_height(wp, _t) + WakeScript.height_at(wp, wake_t, ripples)
	var grad := _wave_gradient(wp, _t) + WakeScript.gradient_at(wp, wake_t, ripples)
	var bob := wave_h
	var roll := clampf(grad.y * 0.6, -0.12, 0.12)
	var pitch := clampf(-grad.x * 0.6, -0.12, 0.12)
	position = Vector3(_pos.x, water_y + bob, _pos.z)
	# quack squash pulse decays
	_squish = maxf(0.0, _squish - delta * 2.0)
	scale = Vector3(1.0 + _squish * 0.6, 1.0 - _squish, 1.0 + _squish * 0.6)
	rotation = Vector3(pitch, _heading, roll)

# Mirrors wave_height() in shaders/water.gd so the duck floats ON the surface.
static func _wave_height(p: Vector2, t: float) -> float:
	var h := 0.0
	h += sin(p.x * 21.0 + t * 1.9) * 0.35
	h += sin(p.y * 33.0 - t * 2.4) * 0.25
	h += sin((p.x + p.y) * 13.0 + t * 1.2) * 0.45
	h += sin((p.x - p.y * 1.7) * 41.0 - t * 3.1) * 0.12
	h += sin(p.x * 137.0 + p.y * 61.0 + t * 4.2) * 0.05
	h += sin(p.x * 83.0 - p.y * 149.0 - t * 3.7) * 0.04
	return h * 0.0035

static func _wave_gradient(p: Vector2, t: float) -> Vector2:
	var e := 0.004
	var hx := _wave_height(p + Vector2(e, 0), t) - _wave_height(p - Vector2(e, 0), t)
	var hy := _wave_height(p + Vector2(0, e), t) - _wave_height(p - Vector2(0, e), t)
	return Vector2(hx, hy) / (2.0 * e)

func _build_body() -> void:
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
	shape.radius = 0.05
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