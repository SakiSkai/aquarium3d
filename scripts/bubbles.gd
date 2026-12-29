extends Node3D
## One dense, left-side bubble column. A single MultiMesh gives us precise
## in-tank motion and surface contact without relying on GPU particle support.

const WakeScript := preload("res://scripts/wake.gd")
const BUBBLE_MESH := preload("res://assets/models/aquarium_bubble_particle.tres")
const BUBBLE_SHADER := preload("res://shaders/bubble.gdshader")
const BUBBLE_COUNT := 88
const COLUMN_X := -0.43
const COLUMN_Z := 0.105

var _floor_y := 0.0
var _water_y := 0.0
var _half_width := 0.0
var _z_back := 0.0
var _z_front := 0.0
var _ripples: Array = []
var _substrate: Node3D
var _multimesh: MultiMesh
var _positions: Array[Vector3] = []
var _velocities: Array[Vector3] = []
var _radii: Array[float] = []
var _phases: Array[float] = []
var _rng := RandomNumberGenerator.new()
var _time := 0.0

func configure(floor_y: float, water_y: float, half_width: float, z_back: float, z_front: float, ripples: Array, substrate: Node3D) -> void:
	_floor_y = floor_y
	_water_y = water_y
	_half_width = half_width
	_z_back = z_back
	_z_front = z_front
	_ripples = ripples
	_substrate = substrate

func _ready() -> void:
	name = "LeftBubbleColumn"
	_rng.randomize()
	var sphere := BUBBLE_MESH.duplicate() as SphereMesh
	var material := ShaderMaterial.new()
	material.shader = BUBBLE_SHADER
	sphere.material = material
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.mesh = sphere
	_multimesh.instance_count = BUBBLE_COUNT
	var column := MultiMeshInstance3D.new()
	column.name = "DenseRisingBubbles"
	column.multimesh = _multimesh
	column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(column)
	var usable_height := maxf(_water_y - _floor_y - 0.055, 0.08)
	for i in BUBBLE_COUNT:
		var phase := _rng.randf_range(0.0, TAU)
		var progress := clampf((float(i) + _rng.randf_range(-0.4, 0.4)) / float(BUBBLE_COUNT), 0.0, 0.98)
		var radius := _rng.randf_range(0.00145, 0.00225)
		var spread := 0.006 + progress * 0.024
		var p := Vector3(
			COLUMN_X + cos(phase) * spread,
			_floor_y + 0.009 + progress * usable_height,
			COLUMN_Z + sin(phase) * spread * 0.58)
		_positions.append(p)
		_velocities.append(Vector3(_rng.randf_range(-0.002, 0.002), _rng.randf_range(0.065, 0.085), _rng.randf_range(-0.002, 0.002)))
		_radii.append(radius)
		_phases.append(phase)
	print("[diag] left bubble column: %d bubbles" % BUBBLE_COUNT)

func _physics_process(delta: float) -> void:
	_time += delta
	var fish_nodes := get_tree().get_nodes_in_group("fish")
	for i in BUBBLE_COUNT:
		var p := _positions[i]
		var v := _velocities[i]
		var phase := _phases[i] + delta * (0.8 + float(i % 7) * 0.055)
		var rise := clampf((p.y - _floor_y) / maxf(_water_y - _floor_y, 0.001), 0.0, 1.0)
		var spread := 0.006 + rise * 0.03
		var target_x := COLUMN_X + cos(phase) * spread
		var target_z := COLUMN_Z + sin(phase * 0.91) * spread * 0.58
		# Ambient water motion keeps the column gently irregular even when fish
		# are distant; flow from nearby fish is layered on top below.
		v.x += (target_x - p.x) * delta * (0.11 + rise * 0.06)
		v.z += (target_z - p.z) * delta * (0.11 + rise * 0.06)
		v.x += sin(phase * 1.7 + _time * 0.7) * delta * 0.0015
		v.z += cos(phase * 1.3 - _time * 0.6) * delta * 0.0012
		for fish in fish_nodes:
			if not is_instance_valid(fish):
				continue
			var separation: Vector3 = p - (fish as Node3D).global_position
			var distance := separation.length()
			if distance >= 0.14:
				continue
			var fish_velocity: Vector3 = fish.get("vel")
			var horizontal := Vector2(separation.x, separation.z)
			var radial := horizontal.normalized() if horizontal.length_squared() > 0.000001 else Vector2.RIGHT
			var speed := Vector2(fish_velocity.x, fish_velocity.z).length()
			var influence := pow(1.0 - distance / 0.14, 2.0)
			# Fish displacement pushes nearby bubbles aside; its trailing current
			# then carries them briefly before the column's buoyancy recentres them.
			v.x += (fish_velocity.x * 0.75 + radial.x * speed * 0.28) * influence * delta * 2.4
			v.z += (fish_velocity.z * 0.75 + radial.y * speed * 0.28) * influence * delta * 2.4
			v.y += fish_velocity.y * influence * delta * 0.12
		v.y = clampf(v.y + delta * 0.003, 0.045, 0.12)
		v.x *= exp(-0.22 * delta)
		v.z *= exp(-0.22 * delta)
		p += v * delta
		var radius := _radii[i]
		if p.y + radius >= _water_y - 0.001:
			if i % 3 == 0:
				WakeScript.add(_ripples, p.x, p.z, _time, _rng.randf_range(0.05, 0.09))
			if i % 8 == 0 and _substrate != null:
				_substrate.call("disturb", Vector3(p.x, _floor_y, p.z), Vector3.UP * 0.02, 0.012, 0.065)
			phase = _rng.randf_range(0.0, TAU)
			p = Vector3(COLUMN_X + _rng.randf_range(-0.012, 0.012), _floor_y + radius + 0.003, COLUMN_Z + _rng.randf_range(-0.010, 0.010))
			v = Vector3(_rng.randf_range(-0.002, 0.002), _rng.randf_range(0.065, 0.085), _rng.randf_range(-0.002, 0.002))
		_positions[i] = p
		_velocities[i] = v
		_phases[i] = phase
		var surface_fade := smoothstep(0.0, 0.035, _water_y - p.y)
		_write_instance(i, p, radius, surface_fade)

func _write_instance(index: int, p: Vector3, radius: float, alpha: float) -> void:
	var x := clampf(p.x, -_half_width + radius + 0.01, _half_width - radius - 0.01)
	var z := clampf(p.z, _z_back + radius + 0.01, _z_front - radius - 0.01)
	var basis := Basis.IDENTITY.scaled(Vector3.ONE * radius)
	_multimesh.set_instance_transform(index, Transform3D(basis, Vector3(x, p.y, z)))
	_multimesh.set_instance_color(index, Color(0.9, 0.97, 1.0, alpha))
