extends Node3D
## RGB LED strip rig: emissive strip along the inner top rim + phase-offset
## colored omni lights underwater. Smooth HSV hue cycling, soft fade on toggle.
## Each strip bar gets its OWN ShaderMaterial with a phase offset so the hue
## chases around the tank (the LED shader is fragment-only by necessity).

const TANK_W := 1.2
const TANK_D := 0.5
const TANK_H := 0.6
const GLASS_T := 0.012

const LIGHT_COUNT := 5
const LIGHT_BASE_ENERGY := 0.45

var _mats: Array = []        # one ShaderMaterial per strip bar
var _mphases: Array = []     # per-bar hue offset (chase)
var _lights: Array = []
var _phases: Array = []
var _hue := 0.0
var _cycle := true
var _rgb_on := true
var _level := 1.0          # smoothed 0..1
var _cycle_speed := 0.055  # hue per second

func _ready() -> void:
	_build_strips()
	_build_underwater_lights()

# ---------------------------------------------------------------- geometry
func _build_strips() -> void:
	var hx := TANK_W * 0.5
	var hz := TANK_D * 0.5
	var y := TANK_H - 0.016
	var t := 0.01
	# [size, position, hue phase] — thin emissive bars tucked under the rim, inside the glass
	var bars: Array = [
		[Vector3(TANK_W - 2.0 * GLASS_T, t, t), Vector3(0, y, hz - GLASS_T - t), 0.0],    # back
		[Vector3(TANK_W - 2.0 * GLASS_T, t, t), Vector3(0, y, -hz + GLASS_T + t), 0.25],  # front
		[Vector3(t, t, TANK_D - 2.0 * GLASS_T), Vector3(-hx + GLASS_T + t, y, 0), 0.5],   # left
		[Vector3(t, t, TANK_D - 2.0 * GLASS_T), Vector3(hx - GLASS_T - t, y, 0), 0.75],   # right
	]
	for b in bars:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b[0]
		mi.mesh = bm
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/led.gdshader")
		mi.material_override = m
		_mats.append(m)
		_mphases.append(float(b[2]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = b[1]
		add_child(mi)

func _build_underwater_lights() -> void:
	var hx := TANK_W * 0.5 - 0.12
	for i in LIGHT_COUNT:
		var l := OmniLight3D.new()
		var f := float(i) / float(LIGHT_COUNT - 1)
		l.position = Vector3(lerpf(-hx, hx, f), TANK_H - 0.05, 0.0)
		l.light_energy = LIGHT_BASE_ENERGY
		l.omni_range = 0.55
		l.light_volumetric_fog_energy = 0.3   # colored god rays through the fog
		l.shadow_enabled = false
		add_child(l)
		_lights.append(l)
		_phases.append(f * 0.35)              # rainbow wave travels along X

# ---------------------------------------------------------------- control
func set_rgb_enabled(on: bool) -> void:
	_rgb_on = on

func set_cycle(on: bool) -> void:
	_cycle = on

func is_rgb_enabled() -> bool:
	return _rgb_on

func is_cycling() -> bool:
	return _cycle

func _process(delta: float) -> void:
	# smooth fade toward target level
	var target := 1.0 if _rgb_on else 0.0
	_level = lerpf(_level, target, clampf(delta * 6.0, 0.0, 1.0))
	if _cycle:
		_hue += _cycle_speed * delta
	for i in _mats.size():
		var m := _mats[i] as ShaderMaterial
		m.set_shader_parameter("hue_base", _hue + _mphases[i])
		m.set_shader_parameter("intensity", 1.0 * _level)
	for i in _lights.size():
		var l := _lights[i] as OmniLight3D
		var h := fmod(_hue + float(_phases[i]), 1.0)
		l.light_color = Color.from_hsv(h, 0.85, 1.0)
		l.light_energy = LIGHT_BASE_ENERGY * _level