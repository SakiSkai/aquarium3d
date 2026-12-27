extends Node3D
## A single fish: procedural skinned mesh + Skeleton3D traveling body wave +
## boid-lite steering (wander, wall avoid, loose schooling, banking roll).
##
## Undulation is a REAL traveling wave: 9 bones (head, 4 spine, 2 caudal,
## 2 pectoral) are posed procedurally every frame; the phase lag between
## bones propagates the wave from head toward tail, amplitude growing
## posteriorly, frequency tied to swim speed. Pectoral fins flap gently;
## the head stays stable. Skinning weights come from fish_mesh.gd.

const FishMeshBuilderScript := preload("res://scripts/fish_mesh.gd")

const TANK_W := 1.2
const TANK_D := 0.5
const GLASS_T := 0.012
const WATER_Y := 0.54

# Bone indices (must match fish_mesh.gd BONE_ORDER).
const B_ROOT := 0
const B_SPINE := 1        # first spine bone index
const B_SPINE_COUNT := 4  # spine bones 1..4
const B_CAUDAL0 := 5
const B_CAUDAL1 := 6
const B_PECTL := 7
const B_PECTR := 8
const B_COUNT := 9

var species: Dictionary = {}

var _mi: MeshInstance3D
var _skel: Skeleton3D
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
var _und_speed := 6.0   # body wiggle frequency (rad/s at cruise)
var _wig_phase := 0.0
var _flap_phase := 0.0
var _L := 0.06
var _H := 0.018
var _W := 0.01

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
	_L = s * 4.0
	_H = _L * 0.30
	_W = _L * 0.16
	var mesh := FishMeshBuilderScript.build({
		"len": _L, "height": _H, "width": _W,
		"segs": 26, "ring": 10,
	})
	_skel = Skeleton3D.new()
	_skel.name = "Skeleton3D"
	add_child(_skel)
	_setup_bones()

	_mi = MeshInstance3D.new()
	_mi.mesh = mesh
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skel.add_child(_mi)

	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/fish.gdshader")
	_mat.set_shader_parameter("col_back", species.get("back", Color.GRAY))
	_mat.set_shader_parameter("col_side", species.get("side", Color.GRAY))
	_mat.set_shader_parameter("col_belly", species.get("belly", Color.WHITE))
	_mat.set_shader_parameter("col_fin", species.get("fin", Color.LIGHT_GRAY))
	_mat.set_shader_parameter("body_len", _L)
	_mat.set_shader_parameter("iridescence", species.get("iridescence", 0.25))
	_und_speed = randf_range(4.5, 7.5)
	_wig_phase = _rng.randf() * TAU
	_mi.material_override = _mat

	_speed_mul = _rng.randf_range(0.75, 1.3)
	_retarget_t = _rng.randf_range(0.0, 2.0)
	_pick_target()
	vel = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.2, 0.2), _rng.randf_range(-1, 1)).normalized() * float(species.get("speed", 0.1))
	add_to_group("fish")

# Bone rest positions: on the body axis (x=0, y=0), z from body parameter t.
func _bone_z(t: float) -> float:
	return -_L * 0.5 + t * _L
func _setup_bones() -> void:
	# This engine build: add_bone(name: String) -> int; hierarchy via
	# set_bone_parent(bone_idx, parent_idx). Order of addition == bone index.
	# Hierarchy: root -> spine0..3 -> caudal0 -> caudal1; pectL/R under root.
	var idx := _skel.add_bone("root")
	assert(idx == B_ROOT)
	var parent := B_ROOT
	for i in range(B_SPINE_COUNT):
		var b := _skel.add_bone("spine%d" % i)
		_skel.set_bone_parent(b, parent)
		parent = b
	var c0 := _skel.add_bone("caudal0")
	_skel.set_bone_parent(c0, parent)
	var c1 := _skel.add_bone("caudal1")
	_skel.set_bone_parent(c1, c0)
	var pl := _skel.add_bone("pectL")
	_skel.set_bone_parent(pl, B_ROOT)
	var pr := _skel.add_bone("pectR")
	_skel.set_bone_parent(pr, B_ROOT)
	assert(_skel.get_bone_count() == B_COUNT)
	for i in range(B_COUNT):
		var z := 0.0
		match i:
			B_ROOT: z = _bone_z(0.08)
			B_CAUDAL0: z = _bone_z(0.93)
			B_CAUDAL1: z = _bone_z(1.02)
			B_PECTL, B_PECTR:
				var side := -1.0 if i == B_PECTL else 1.0
				_skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3(side * _W * 0.6, -_H * 0.1, _bone_z(0.16))))
				continue
		_skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, Vector3(0, 0, z)))

# Pose the skeleton with a traveling body wave. Called every frame.
func _pose_skeleton(spd: float, cruise: float) -> void:
	var phase := _wig_phase
	# Amplitude envelope grows toward the tail; head bone stays ~stable.
	var amp_base := 0.10 * clampf(spd / maxf(cruise, 0.001), 0.4, 2.0)
	var lag := 0.95 # radians of phase delay per bone
	# Spine chain: cumulative yaw rotation about each bone's local Y.
	for i in range(B_SPINE_COUNT):
		var k := float(i + 1)
		var env := pow(k / float(B_SPINE_COUNT), 1.35)
		var ang := sin(phase - lag * k) * amp_base * env
		# Gentle vertical undulation component (smaller).
		var vang := sin(phase - lag * k + 0.6) * amp_base * env * 0.3
		var xform := Transform3D(Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, vang), Vector3(0, 0, _bone_z(FishMeshBuilderScript.BONE_T[B_SPINE + i])))
		_skel.set_bone_global_pose(B_SPINE + i, xform)
	# Caudal bones add tail flick on top of the chain.
	var c0 := sin(phase - lag * (B_SPINE_COUNT + 0.5)) * amp_base * 1.6
	var c1 := sin(phase - lag * (B_SPINE_COUNT + 1.6)) * amp_base * 2.2
	_skel.set_bone_global_pose(B_CAUDAL0, Transform3D(Basis(Vector3.UP, c0), Vector3(0, 0, _bone_z(0.93))))
	_skel.set_bone_global_pose(B_CAUDAL1, Transform3D(Basis(Vector3.UP, c1), Vector3(0, 0, _bone_z(1.02))))
	# Root bone: tiny corrective counter-roll for stability.
	_skel.set_bone_global_pose(B_ROOT, Transform3D(Basis(Vector3.UP, sin(phase - lag * 0.4) * amp_base * 0.08), Vector3(0, 0, _bone_z(0.08))))
	# Pectoral fins: slow gentle flap around the forward (Z) axis, phase-offset per side.
	var flap := sin(_flap_phase) * 0.35
	var flap2 := sin(_flap_phase + 1.1) * 0.35
	_skel.set_bone_global_pose(B_PECTL, Transform3D(Basis(Vector3.FORWARD, flap) * Basis(Vector3.UP, 0.15), Vector3(-_W * 0.6, -_H * 0.1, _bone_z(0.16))))
	_skel.set_bone_global_pose(B_PECTR, Transform3D(Basis(Vector3.FORWARD, flap2) * Basis(Vector3.UP, -0.15), Vector3(_W * 0.6, -_H * 0.1, _bone_z(0.16))))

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
	self.basis = basis

	# --- skeletal traveling wave (speed-tied frequency & amplitude) ---
	_wig_phase += delta * _und_speed * clampf(spd / maxf(cruise, 0.001), 0.5, 2.2)
	_flap_phase += delta * clampf(_und_speed * 0.45, 1.5, 4.0)
	_pose_skeleton(spd, cruise)