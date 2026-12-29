extends Node3D
## A single fish: vendored GLB skinned model (kintzo/aquarium-fish-closeup)
## driven by the pack's animation clips, plus boid-lite steering.
##
## The GLB supplies the body mesh, skin, textures and gait clips
## (Hover/Slow/Cruise/Fast/... loops, Burst/Brake/Turn* one-shots).
## This script owns locomotion only: wander, wall avoid, loose schooling,
## speed-tied gait selection, depth banding, banking roll.
##
## Rig convention (matches orientation basis below): +Y up, -Z forward.

const LOOP_CLIPS := ["Hover", "Slow", "Cruise", "Fast", "Ascend", "Descend", "Stabilize", "Breathe", "Mouth"]
const ONE_SHOT_CLIPS := ["Burst", "Brake", "TurnLeft", "TurnRight", "TightTurn"]

## Tank dims are pushed in by main.gd at spawn (set()) so fish bounds follow
## the active proto; the defaults here are Proto A dims as a safe fallback.
var TANK_W := 1.2
var TANK_D := 0.45
var GLASS_T := 0.008
var WATER_Y := 0.455
var FLOOR_Y := 0.048
var Z_BACK := -0.217
var Z_FRONT := 0.217
var BOW := false
var BOW_SAG := 0.0
var substrate: Node3D

var species: Dictionary = {}

var _player: AnimationPlayer
var _clip := ""            # current loop clip name
var _clip_cruise_len := 1.0 # clip length of "Cruise" for this species (beat calibration)
var vel := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _target := Vector3.ZERO
var _retarget_t := 0.0
var _speed_mul := 1.0
var _peers: Array = []
var _peers_cached := false
var _roll := 0.0
var _prev_fwd := Vector3.FORWARD
var _turn_cd := 0.0        # turn one-shot cooldown timer
var _oneshot_active := false
var _sand_disturb_cd := 0.0
var _obstacles: Array[Node3D] = []
var _obstacles_cached := false

var _hx: float
var _hz: float
var _back_z: float
var _y_bot: float          # bottom of this species' depth band
var _y_top: float          # top of this species' depth band

func _ready() -> void:
	_rng.randomize()
	_hx = TANK_W * 0.5 - GLASS_T
	_hz = TANK_D * 0.5 - GLASS_T
	_back_z = Z_BACK

	# --- instance the GLB and calibrate scale to the species' real length ---
	var scene: PackedScene = load(species.get("glb", ""))
	if scene == null:
		push_error("fish: missing GLB for species " + str(species.get("name", "?")))
		queue_free()
		return
	var model := scene.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
	add_child(model)
	var len_m := float(species.get("length_m", 0.05))
	var span := _rest_z_span(model)
	if span > 0.001:
		var s := len_m / span
		model.scale = Vector3(s, s, s)
	_player = model.find_children("*", "AnimationPlayer", true, false)[0] if not model.find_children("*", "AnimationPlayer", true, false).is_empty() else null
	if _player:
		_prepare_animations()
		_play_loop("Cruise")
	# Start inside this species' depth band (main spawns loosely; correct now).
	var floor_clearance := maxf(0.012, len_m * 0.42)
	var swim_floor := FLOOR_Y + floor_clearance
	var y0 := lerpf(WATER_Y - 0.03, swim_floor, float(species.get("depth_frac", 0.5)))
	global_position = Vector3(global_position.x, clampf(y0 + _rng.randf_range(-0.03, 0.03), swim_floor, WATER_Y - 0.02), global_position.z)

	var cruise := float(species.get("cruise", 0.07))
	_speed_mul = _rng.randf_range(0.75, 1.3)
	_retarget_t = _rng.randf_range(0.0, 2.0)
	vel = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.2, 0.2), _rng.randf_range(-1, 1)).normalized() * cruise

	# Depth band: fraction 0 = surface, 1 = bed (species_parameters convention).
	var frac := clampf(float(species.get("depth_frac", 0.5)), 0.0, 1.0)
	var col_bot := swim_floor
	var col_top := WATER_Y - 0.02
	var band := 0.055
	var pref := lerpf(col_top, col_bot, frac)
	_y_top = clampf(pref + band, col_bot + 0.01, col_top)
	_y_bot = clampf(pref - band, col_bot, col_top - 0.01)
	_pick_target()
	if _blocked_by_rock(global_position):
		global_position = _target

	add_to_group("fish")

func _play_loop(name: String) -> void:
	if _player == null or name == _clip:
		return
	_clip = name
	_player.play(name, 0.12)

func _play_oneshot(name: String) -> void:
	if _player == null or not _player.has_animation(name):
		return
	_player.play(name, 0.1)

func _prepare_animations() -> void:
	# Force linear looping on the gait clips; one-shots stay non-looping.
	for clip in _player.get_animation_list():
		var anim := _player.get_animation(clip)
		if clip in LOOP_CLIPS:
			anim.loop_mode = Animation.LOOP_LINEAR
	# Beat calibration: "Cruise" spans 3 tail beats (animation_reference.md).
	# scale the player so beats/sec matches the species' tail_hz.
	_clip_cruise_len = maxf(_player.get_animation("Cruise").length, 0.001) if _player.has_animation("Cruise") else 1.0
	var natural := 3.0 / _clip_cruise_len # beats/sec at playback 1.0
	var hz := float(species.get("tail_hz", natural))
	_player.speed_scale = clampf(hz / natural, 0.25, 4.0)

# Union of mesh Z extents in rest pose (pre-animation); used to calibrate
# the node scale so the model's body length matches the species length.
func _rest_z_span(n: Node) -> float:
	var acc := AABB()
	var first := true
	for c in n.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.mesh:
				var a := mi.transform * mi.mesh.get_aabb()
				acc = a if first else acc.merge(a)
				first = false
	return acc.size.z if not first else 0.0

func _pick_target() -> void:
	_cache_obstacles()
	for attempt in 12:
		var tx := _rng.randf_range(-_hx + 0.06, _hx - 0.06)
		var zmax := _front_z_at(tx) - 0.05
		var candidate := Vector3(
			tx,
			_rng.randf_range(_y_bot + 0.02, _y_top - 0.02),
			_rng.randf_range(_back_z + 0.05, maxf(_back_z + 0.06, zmax)))
		if not _blocked_by_rock(candidate):
			_target = candidate
			break
	_retarget_t = _rng.randf_range(2.5, 6.0)

func _cache_obstacles() -> void:
	if _obstacles_cached:
		return
	_obstacles_cached = true
	for node in get_tree().get_nodes_in_group("tank_obstacles"):
		if node is Node3D:
			_obstacles.append(node as Node3D)

func _blocked_by_rock(p: Vector3) -> bool:
	var fish_len := float(species.get("length_m", 0.05)) * 1.25
	for obstacle in _obstacles:
		var local := obstacle.to_local(p)
		var top := float(obstacle.get_meta("obstacle_top_y", 0.03))
		if local.y - fish_len * 0.25 > top + 0.006:
			continue
		var rx := float(obstacle.get_meta("obstacle_half_x", 0.03)) + fish_len * 0.22
		var rz := float(obstacle.get_meta("obstacle_half_z", 0.03)) + fish_len * 0.22
		var ellipse := Vector2(local.x / rx, local.z / rz)
		if ellipse.length_squared() < 1.0:
			return true
	return false

func _cache_peers() -> void:
	if _peers_cached:
		return
	_peers_cached = true
	var name := String(species.get("name", ""))
	for n in get_tree().get_nodes_in_group("fish"):
		if n != self and n.species.get("name", "") == name:
			_peers.append(n)

func _process(delta: float) -> void:
	_cache_peers()
	var cruise := float(species.get("cruise", 0.07)) * _speed_mul
	var max_spd := float(species.get("max_spd", cruise * 2.0)) * _speed_mul
	var drag := float(species.get("drag", 2.4))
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
	if pos.z < _back_z + m: acc.z += (_back_z + m - pos.z) / m * cruise * 6.0
	var local_front := _front_z_at(pos.x)
	if pos.z > local_front - m: acc.z -= (pos.z - (local_front - m)) / m * cruise * 6.0
	if pos.y < _y_bot + 0.03: acc.y += (_y_bot + 0.03 - pos.y) / 0.03 * cruise * 6.0
	if pos.y > _y_top - 0.03: acc.y -= (pos.y - (_y_top - 0.03)) / 0.03 * cruise * 6.0
	# Rock steering uses the same footprints as the static collision bodies.
	var fish_len := float(species.get("length_m", 0.05)) * 1.25
	for obstacle in _obstacles:
		var local := obstacle.to_local(pos)
		var top := float(obstacle.get_meta("obstacle_top_y", 0.03))
		if local.y - fish_len * 0.25 > top + 0.006:
			continue
		var rx := float(obstacle.get_meta("obstacle_half_x", 0.03)) + fish_len * 0.22
		var rz := float(obstacle.get_meta("obstacle_half_z", 0.03)) + fish_len * 0.22
		var normalized := Vector2(local.x / rx, local.z / rz)
		var radial := normalized.length()
		if radial < 1.65:
			var away_local := Vector3(local.x / (rx * rx), 0.0, local.z / (rz * rz))
			if away_local.length_squared() < 0.000001:
				away_local = Vector3.RIGHT
			var direction := (obstacle.global_basis * away_local.normalized()).normalized()
			var force := (1.65 - radial) / 0.65
			acc += direction * force * cruise * 6.0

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
		sin(Time.get_ticks_msec() * 0.0007 + _rng.randf() * 6.28),
		sin(Time.get_ticks_msec() * 0.0005 + _rng.randf() * 6.28) * 0.4,
		cos(Time.get_ticks_msec() * 0.0006 + _rng.randf() * 6.28)) * cruise * 0.15

	# --- integrate ---
	vel += acc * delta
	# linear drag: exponential velocity decay toward zero (species param).
	vel *= exp(-drag * delta * 0.25)
	var spd := vel.length()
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
	# Floor proximity is an interaction event, not a rigid-body response: the
	# fish rig remains kinematic, with its body clearance included in the limit.
	_sand_disturb_cd = maxf(0.0, _sand_disturb_cd - delta)
	if substrate and pos.y <= FLOOR_Y + maxf(0.025, fish_len * 0.65) and _sand_disturb_cd <= 0.0:
		substrate.call("disturb", Vector3(pos.x, FLOOR_Y, pos.z), vel, maxf(0.018, fish_len * 0.45), clampf(spd / maxf(cruise, 0.01) * 0.16, 0.08, 0.7))
		_sand_disturb_cd = 0.22
	# hard clamp inside the species' depth band with soft bounce
	if pos.x < -_hx + 0.015:
		pos.x = -_hx + 0.015; vel.x = abs(vel.x) * 0.5
	if pos.x > _hx - 0.015:
		pos.x = _hx - 0.015; vel.x = -abs(vel.x) * 0.5
	if pos.z < _back_z + 0.015:
		pos.z = _back_z + 0.015; vel.z = abs(vel.z) * 0.5
	var front_limit := _front_z_at(pos.x) - 0.015
	if pos.z > front_limit:
		pos.z = front_limit; vel.z = -abs(vel.z) * 0.5
	for obstacle in _obstacles:
		var local := obstacle.to_local(pos)
		var top := float(obstacle.get_meta("obstacle_top_y", 0.03))
		if local.y - fish_len * 0.25 > top + 0.006:
			continue
		var rx := float(obstacle.get_meta("obstacle_half_x", 0.03)) + fish_len * 0.22
		var rz := float(obstacle.get_meta("obstacle_half_z", 0.03)) + fish_len * 0.22
		var normalized := Vector2(local.x / rx, local.z / rz)
		if normalized.length_squared() < 1.0:
			if normalized.length_squared() < 0.000001:
				normalized = Vector2.RIGHT
			else:
				normalized = normalized.normalized()
			local.x = normalized.x * rx
			local.z = normalized.y * rz
			pos = obstacle.to_global(local)
			var away_local := Vector3(local.x / (rx * rx), 0.0, local.z / (rz * rz)).normalized()
			var direction := (obstacle.global_basis * away_local).normalized()
			vel += direction * cruise * 0.5
	if pos.y < _y_bot:
		pos.y = _y_bot; vel.y = abs(vel.y) * 0.5
	if pos.y > _y_top:
		pos.y = _y_top; vel.y = -abs(vel.y) * 0.5
	global_position = pos

	# --- orientation: model nose is at local -Z, so local +Z = -forward ---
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

	# --- gait selection: speed-tied loop clip + occasional turn one-shot ---
	if _player:
		if _oneshot_active:
			# A directional turn clip is playing; resume the loop when it ends.
			if not _player.is_playing():
				_oneshot_active = false
				_clip = ""
		else:
			var r := spd / maxf(cruise, 0.001)
			if r < 0.5:
				_play_loop("Hover")
			elif r < 0.85:
				_play_loop("Slow")
			elif r < 1.3:
				_play_loop("Cruise")
			else:
				_play_loop("Fast")
			_turn_cd -= delta
			if _turn_cd <= 0.0 and absf(turn) > 2.1:
				# hard horizontal turn: play the directional turn one-shot
				_play_oneshot("TurnRight" if turn < 0.0 else "TurnLeft")
				_oneshot_active = true
				_clip = ""
				_turn_cd = 2.0

func _front_z_at(x: float) -> float:
	if not BOW or BOW_SAG <= 0.0:
		return _hz
	var hx := TANK_W * 0.5 - GLASS_T
	var radius := (hx * hx + BOW_SAG * BOW_SAG) / (2.0 * BOW_SAG)
	var center_z := Z_FRONT + BOW_SAG - radius
	return center_z + sqrt(maxf(radius * radius - x * x, 0.0))
