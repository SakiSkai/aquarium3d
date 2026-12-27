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
	# gentle bob + roll/pitch, like it is floating
	var bob := sin(_t * 1.4) * 0.0025
	var roll := sin(_t * 0.9 + 1.3) * 0.05
	var pitch := sin(_t * 1.1) * 0.04
	position = Vector3(_pos.x, water_y + bob, _pos.z)
	# quack squash pulse decays
	_squish = maxf(0.0, _squish - delta * 2.0)
	scale = Vector3(1.0 + _squish * 0.6, 1.0 - _squish, 1.0 + _squish * 0.6)
	rotation = Vector3(pitch, _heading, roll)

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

func _mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = 0.0
	return m

func _add_sphere(mat: StandardMaterial3D, r: float, scl: Vector3, at: Vector3) -> void:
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

func _add_box(mat: StandardMaterial3D, size_v: Vector3, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size_v
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	add_child(mi)