extends Camera3D
## Unified free-fly viewport camera (DCC / game-spectator style rig).
##
## Model: a focus point F plus a spherical offset (yaw, pitch, distance).
## The camera sits at  F - forward(yaw, pitch) * distance  and always looks at F.
##   - wheel      : exponential dolly toward/away from F (macro -> wide)
##   - WASD       : fly F relative to camera yaw, speed scales with distance
##   - Space/Shift: rise / descend
##   - Ctrl / Alt : 4x boost / 0.1x precision while held
##   - RMB hold   : temporary mouse-look (no capture needed)
##   - LMB click  : toggle pointer capture for continuous mouse-look
##   - Esc         : release pointer capture (frees mouse for UI)
##   - MMB drag   : pan F in the camera plane (track dolly)
##   - double-click: raycast-focus F onto the point under the cursor
##   - R          : reset to default framing
##
## All motion is frame-rate independent: alpha = 1 - exp(-k * dt).

const LOOK_SENS := 0.0025          # rad per pixel of mouse motion
const BASE_SPEED := 0.4375          # m/s of focus travel at 1 m focus distance (+25%)
const MIN_DIST := 0.015            # macro zoom limit (m)
const MAX_DIST := 25.0             # wide zoom limit (m)
const PITCH_LIMIT := deg_to_rad(89.9)
const ZOOM_STEP := 0.85            # distance multiplier per wheel notch
const BOUNDS := 20.0               # focus stays within +/- 20 m of origin
const FAR_PLANE := 150.0
const DEFAULT_POSE := [Vector3(0, 0.3, 0), 0.0, 0.0, 0.70]  # focus, yaw°, pitch°, dist — straight-on front, tank fills frame width

var _focus := Vector3.ZERO         # smoothed actual focus point
var _want := Vector3.ZERO          # goal focus point (WASD/pan integrate into it)
var _yaw := 0.0
var _pitch := 0.0
var _dist := 1.6
var _dist_t := 1.6                 # zoom target (wheel writes this, _process eases)
var _vel := Vector3.ZERO           # WASD inertia
var _follow: Node3D                # duck-cam lock: focus tracks this node
var _captured := false

func _ready() -> void:
	far = FAR_PLANE
	current = true
	set_pose.call_deferred(
		DEFAULT_POSE[0], DEFAULT_POSE[1], DEFAULT_POSE[2], DEFAULT_POSE[3])

# ---------------------------------------------------------------- public API
## Snap the rig instantly (automation / screenshots / reset).
func set_pose(focus: Vector3, yaw_deg: float, pitch_deg: float, distance: float) -> void:
	_want = focus.clamp(Vector3(-BOUNDS, -BOUNDS, -BOUNDS), Vector3(BOUNDS, BOUNDS, BOUNDS))
	_focus = _want
	_yaw = deg_to_rad(yaw_deg)
	_pitch = clampf(deg_to_rad(pitch_deg), -PITCH_LIMIT, PITCH_LIMIT)
	_dist = clampf(distance, MIN_DIST, MAX_DIST)
	_dist_t = _dist
	_vel = Vector3.ZERO

func get_focus() -> Vector3:
	return _focus

## Duck-cam follow lock: the focus point tracks a moving target (the duck).
## Entering follow frames the subject close-up; wheel zoom and orbit still work,
## and any WASD/Space/Shift input releases the lock (user takes manual control).
func set_follow_target(target: Node3D, close_dist := 0.18) -> void:
	_follow = target
	if _dist_t > 0.5:
		_dist_t = close_dist   # close-up framing for a small moving subject
func clear_follow_target() -> void:
	_follow = null
func is_following() -> bool:
	return _follow != null
func get_follow_target() -> Node3D:
	return _follow

# ---------------------------------------------------------------- input
func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return # frozen by the pause overlay; ESC is owned by main.gd while paused
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.keycode == KEY_ESCAPE and _captured:
			_release_capture()
		elif k.keycode == KEY_R:
			_follow = null
			set_pose(DEFAULT_POSE[0], DEFAULT_POSE[1], DEFAULT_POSE[2], DEFAULT_POSE[3])
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _captured or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			_look(mm.relative)
		elif Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			_pan(mm.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				_zoom(mb.button_index == MOUSE_BUTTON_WHEEL_UP)
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					if mb.double_click:
						_focus_pick()
					else:
						_toggle_capture()
			MOUSE_BUTTON_RIGHT:
				# RMB hold = temporary look; nothing to track beyond is_mouse_button_pressed
				pass

func _look(rel: Vector2) -> void:
	_yaw -= rel.x * LOOK_SENS
	_pitch = clampf(_pitch - rel.y * LOOK_SENS, -PITCH_LIMIT, PITCH_LIMIT)

func _zoom(zoom_in: bool) -> void:
	_dist_t = clampf(_dist_t * (ZOOM_STEP if zoom_in else 1.0 / ZOOM_STEP), MIN_DIST, MAX_DIST)

func _pan(rel: Vector2) -> void:
	# Track dolly: drag speed scales with focus distance so the world feels
	# "grabbed" at any zoom level.
	var scale := _dist * 0.0016
	var right := global_transform.basis.x
	var up := global_transform.basis.y
	_want += (-right * rel.x + up * rel.y) * scale
	_want = _want.clamp(Vector3(-BOUNDS, -BOUNDS, -BOUNDS), Vector3(BOUNDS, BOUNDS, BOUNDS))

func _toggle_capture() -> void:
	_captured = not _captured
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _captured else Input.MOUSE_MODE_VISIBLE

func _release_capture() -> void:
	if _captured:
		_captured = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _focus_pick() -> void:
	# Maya-style frame/focus: raycast through the cursor, move focus to the hit.
	var vp := get_viewport()
	if vp == null:
		return
	var mouse_pos := vp.get_mouse_position()
	var origin := project_ray_origin(mouse_pos)
	var dir := project_ray_normal(mouse_pos)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 200.0, 0xFFFFFFFF)
	var hit := space.intersect_ray(q)
	if hit is Dictionary and hit.has("position"):
		_want = (hit["position"] as Vector3).clamp(
			Vector3(-BOUNDS, -BOUNDS, -BOUNDS), Vector3(BOUNDS, BOUNDS, BOUNDS))
	else:
		_want = (origin + dir * MAX_DIST).clamp(
			Vector3(-BOUNDS, -BOUNDS, -BOUNDS), Vector3(BOUNDS, BOUNDS, BOUNDS))

# ---------------------------------------------------------------- per-frame rig update
func _process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.1)
	# --- WASD fly (adaptive speed: slow, precise when zoomed in on macro scale)
	var speed := BASE_SPEED * maxf(_dist_t, MIN_DIST)
	if Input.is_key_pressed(KEY_CTRL):
		speed *= 4.0
	elif Input.is_key_pressed(KEY_ALT):
		speed *= 0.1
	# forward follows the full view direction (yaw + pitch): looking down + W dives
	var fwd := Vector3(-sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): move += fwd
	if Input.is_key_pressed(KEY_S): move -= fwd
	if Input.is_key_pressed(KEY_D): move += right
	if Input.is_key_pressed(KEY_A): move -= right
	if Input.is_key_pressed(KEY_SPACE): move += Vector3.UP
	if Input.is_key_pressed(KEY_SHIFT): move -= Vector3.UP
	# duck-cam follow lock: any movement input releases it
	if _follow != null and (move != Vector3.ZERO or not _follow.is_inside_tree()):
		_follow = null
	if _follow != null:
		_want = _follow.global_position
	var desired := Vector3.ZERO
	if move != Vector3.ZERO:
		desired = move.normalized() * speed
	# inertia: ease velocity toward the desired one (and decay to rest)
	_vel = _vel.lerp(desired, 1.0 - exp(-10.0 * dt))
	_want += _vel * dt
	_want = _want.clamp(Vector3(-BOUNDS, -BOUNDS, -BOUNDS), Vector3(BOUNDS, BOUNDS, BOUNDS))
	# --- easing
	_focus = _focus.lerp(_want, 1.0 - exp(-12.0 * dt))
	_dist = lerpf(_dist, _dist_t, 1.0 - exp(-14.0 * dt))
	# --- apply rig transform
	var f := Vector3(-sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch))
	position = _focus - f * _dist
	look_at(_focus, Vector3.UP)
	# adaptive near plane: keeps macro zoom from clipping through tiny fish/glass
	near = clampf(_dist * 0.02, 0.001, 0.05)