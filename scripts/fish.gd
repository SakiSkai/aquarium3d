extends Node3D
## A single fish: procedural mesh + boid-lite steering (wander, wall avoid,
## loose schooling with same-species peers, banking roll, speed-tied undulation).

const FishMeshBuilderScript := preload("res://scripts/fish_mesh.gd")

const TANK_W := 1.2
const TANK_D := 0.5
const GLASS_T := 0.012
const WATER_Y := 0.54

var species: Dictionary = {}

var _mi: MeshInstance3D
var _mat: ShaderMaterial
var vel := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _target := Vector3.ZERO
var _retarget_t := 0.0
var _speed_mul := 1.0
var _peers: Array = []
var _peers_cached := false
var _roll := 0.0
var _prev_fwd := Vector3.FORWARD
var _t := 0.0
var _und_speed := 6.0   # body wiggle frequency
var _wig_phase := 0.0

var _hx: float
var _hz: float
var _y_min: float
var _y_max: float

func _ready() -> void:
	_rng.randomize()
	_hx = TANK_W * 0.5 - GLASS_T
	_hz = TANK_D * 0.5 - GLASS_T
	_y_min = GLASS_T + 0.02
	_y_max = WATER_Y - 0.02

	var s: float = float(species.get("size", 0.03))
	var L := s * 4.0
	var mesh := FishMeshBuilderScript.build({
		"len": L, "height": L * 0.30, "width": L * 0.16,
		"segs": 26, "ring": 10,
	})
	_mi = MeshInstance3D.new()
	_mi.mesh = mesh
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)

	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/fish.gdshader")
	_mat.set_shader_parameter("col_back", species.get("back", Color.GRAY))
	_mat.set_shader_parameter("col_side", species.get("side", Color.GRAY))
	_mat.set_shader_parameter("col_belly", species.get("belly", Color.WHITE))
	_mat.set_shader_parameter("col_fin", species.get("fin", Color.LIGHT_GRAY))
	_mat.set_shader_parameter("body_len", L)
	_und_speed = randf_range(4.5, 7.5)
	_wig_phase = _rng.randf() * TAU
	_mi.material_override = _mat

	_speed_mul = _rng.randf_range(0.75, 1.3)
	_retarget_t = _rng.randf_range(0.0, 2.0)
	_pick_target()
	vel = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.2, 0.2), _rng.randf_range(-1, 1)).normalized() * float(species.get("speed", 0.1))
	add_to_group("fish")

func _pick_target() -> void:
	_target = Vector3(
		_rng.randf_range(-_hx + 0.06, _hx - 0.06),
		_rng.randf_range(_y_min + 0.03, _y_max - 0.03),
		_rng.randf_range(-_hz + 0.05, _hz - 0.05))
	_retarget_t = _rng.randf_range(2.5, 6.0)

func _cache_peers() -> void:
	if _peers_cached:
		return
	_peers_cached = true
	var name := String(species.get("name", ""))
	for n in get_tree().get_nodes_in_group("fish"):
		if n != self and n.species.get("name", "") == name:
			_peers.append(n)

func _process(delta: float) -> void:
	_t += delta
	_cache_peers()
	var cruise := float(species.get("speed", 0.1)) * _speed_mul
	var pos := global_position
	var acc := Vector3.ZERO

	# --- wander toward current target ---
	_retarget_t -= delta
	if _retarget_t <= 0.0 or pos.distance_to(_target) < 0.05:
		_pick_target()
	var to_target := _target - pos
	if to_target.length_squared() > 0.0001:
		acc += to_target.normalized() * cruise * 2.0

	# --- glass wall avoidance (soft push-back inside margin) ---
	var m := 0.07
	if pos.x < -_hx + m: acc.x += (_hx - m - pos.x) / m * cruise * 6.0
	if pos.x > _hx - m: acc.x -= (pos.x - (_hx - m)) / m * cruise * 6.0
	if pos.z < -_hz + m: acc.z += (_hz - m - pos.z) / m * cruise * 6.0
	if pos.z > _hz - m: acc.z -= (pos.z - (_hz - m)) / m * cruise * 6.0
	if pos.y < _y_min + 0.03: acc.y += (_y_min + 0.03 - pos.y) / 0.03 * cruise * 6.0
	if pos.y > _y_max - 0.03: acc.y -= (pos.y - (_y_max - 0.03)) / 0.03 * cruise * 6.0

	# --- loose schooling: separation + alignment + weak cohesion ---
	if not _peers.is_empty():
		var sep := Vector3.ZERO
		var ali := Vector3.ZERO
		var coh := Vector3.ZERO
		var n := 0
		for p in _peers:
			var d: Vector3 = pos - p.global_position
			var dist: float = d.length()
			if dist < 0.18 and dist > 0.0001:
				sep += d.normalized() * (0.18 - dist) / 0.18
				ali += p.vel
				coh += p.global_position
				n += 1
		if n > 0:
			acc += sep * cruise * 5.0
			acc += (ali / float(n)).normalized() * cruise * 0.8
			acc += ((coh / float(n)) - pos).normalized() * cruise * 0.3

	# --- gentle noise wander ---
	acc += Vector3(
		sin(_t * 0.7 + _rng.randf() * 6.28),
		sin(_t * 0.5 + _rng.randf() * 6.28) * 0.4,
		cos(_t * 0.6 + _rng.randf() * 6.28)) * cruise * 0.15

	# --- integrate ---
	vel += acc * delta
	var spd := vel.length()
	var max_spd := cruise * 1.8
	var min_spd := cruise * 0.35
	if spd > max_spd:
		vel = vel / spd * max_spd
		spd = max_spd
	elif spd < min_spd:
		if spd < 0.0001:
			vel = Vector3(1, 0, 0) * min_spd
		else:
			vel = vel / spd * min_spd
		spd = min_spd

	pos += vel * delta
	# hard clamp inside water volume with soft bounce
	if pos.x < -_hx + 0.015:
		pos.x = -_hx + 0.015; vel.x = abs(vel.x) * 0.5
	if pos.x > _hx - 0.015:
		pos.x = _hx - 0.015; vel.x = -abs(vel.x) * 0.5
	if pos.z < -_hz + 0.015:
		pos.z = -_hz + 0.015; vel.z = abs(vel.z) * 0.5
	if pos.z > _hz - 0.015:
		pos.z = _hz - 0.015; vel.z = -abs(vel.z) * 0.5
	if pos.y < _y_min:
		pos.y = _y_min; vel.y = abs(vel.y) * 0.5
	if pos.y > _y_max:
		pos.y = _y_max; vel.y = -abs(vel.y) * 0.5
	global_position = pos

	# --- orientation: mesh nose is at local -Z, so local +Z = -forward ---
	var fwd := vel.normalized()
	var z_ax := -fwd
	var up := Vector3.UP
	var x_ax := up.cross(z_ax)
	if x_ax.length_squared() < 0.001:
		x_ax = Vector3.RIGHT
	x_ax = x_ax.normalized()
	var y_ax := z_ax.cross(x_ax)
	var basis := Basis(x_ax, y_ax, z_ax).orthonormalized()

	# banking roll from horizontal turn rate
	var turn := _prev_fwd.cross(fwd).y / maxf(delta, 0.001)
	_roll = lerpf(_roll, clamp(-turn * 0.25, -0.7, 0.7), clamp(delta * 3.0, 0.0, 1.0))
	_prev_fwd = fwd
	if absf(_roll) > 0.001:
		var q := Quaternion(basis) * Quaternion(Vector3(0, 0, 1), _roll)
		basis = Basis(q)
	# Body undulation: speed-tied yaw wiggle. (The fish shader is fragment-only
	# by necessity — vertex() writes silently kill the draw in this engine build.)
	var amp := clampf(spd / maxf(cruise, 0.001), 0.35, 2.2)
	basis = basis * Basis(Vector3.UP, sin(_t * _und_speed + _wig_phase) * 0.05 * amp)
	self.basis = basis