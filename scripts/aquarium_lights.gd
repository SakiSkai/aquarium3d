extends Node3D
## Natural aquarium LED rig (replaces the old RGB hue-chase rig).
##
## Design (see docs/aquarium-lighting-research.md for the sourced numbers):
##   - No hue cycling anywhere. All colors come from blackbody (Planckian)
##     approximations of real fixture channels, plus one explicit deep-blue
##     "moonlight" night channel like real controllers offer.
##   - Anchor-driven placement is kept: <P>_LED_<channel>[_NN] empties baked
##     into the frame GLBs still locate one down-facing SpotLight3D per channel centroid.
##
## Channel model (day mode):
##   cool        -> main white channel, ~7000 K (freshwater planted daylight)
##   warmL/warmR -> warm-white accent channels, ~3000 K (color rendering)
##   back/front/left/right (proto B walls) -> neutral ~5000 K low wash
##   OMNI underwater accents -> restrained deep-blue water-column accent
##
## Moon mode: white/warm channels fade out, the deep-blue night channel takes
## over at a few percent of day output — like a real fixture's moonlight mode.
##
## The rig is the scene's main light source and pushes its current spectrum +
## level into the coupled assets each frame (water surface, sand caustics,
## volumetric fog, GLB emissive chip materials).
##
## main.gd assigns `glb_root` before add_child so anchors are ready in _ready().

const KELVIN_MAIN := 7000.0        # main white channel (planted-tank daylight)
const KELVIN_WARM := 3000.0        # warm-white accent / color rendering
const KELVIN_NEUTRAL := 5000.0     # neutral wall wash (proto B)
const MOON_COLOR := Color(0.22, 0.38, 1.0)  # deep-blue night channel (~450 nm LED look)

## Relative channel energies, day mode. Ratios follow the research table in
## docs/aquarium-lighting-research.md (white-dominant, warm accent small,
## moon channel a few percent of day output). Scaled by MASTER_ENERGY.
const MASTER_ENERGY := 0.55
const E_MAIN := 1.00
const E_WARM := 0.30
const E_WALL := 0.18
const E_ACCENT := 0.10
const MOON_ENERGY := 0.045          # night channel output vs day master
const CHANNEL_RANGE := 0.65
const UNDERWATER_RANGE := 0.315

## Emissive chip materials baked in the GLBs (resource_name -> day role).
## Opal diffuser and proto B's green channel read as the main white role so
## every fixture face follows the rig (no independent drift, no stray hues).
const MAT_ROLE := {"MAT_led_cool": "main", "MAT_led_warm": "warm", "MAT_opal": "warm", "MAT_led_green": "main"}

var glb_root: Node3D          # set by main.gd before add_child

var _chan_lights: Array = []  # [{light, role, phase-energy}]
var _accent_lights: Array = []
var _chip_mats: Array = []    # [{mat, role}]
var _master_on := true
var _moon := false
var _master_level := 1.0      # smoothed 0..1 (LED on/off)
var _moon_level := 0.0        # smoothed 0..1 (day <-> moon crossfade)

# Coupled targets (set by main.gd after build)
var _water_mat: ShaderMaterial
var _sand_mat: ShaderMaterial
var _env: Environment

# Latest blended output, for coupling + diagnostics
var _out_color := Color.WHITE
var _out_energy := 0.0
var _lamp_pos := Vector3.ZERO   # world centroid of the rig lights (water Snell coupling)

func _ready() -> void:
	var anchors := _scan_anchors()
	_build_channel_lights(anchors)
	_build_underwater_accents(anchors)
	_collect_chip_materials()
	# World centroid of the above-water channel lights -> water shader Snell
	# coupling. Lights are children of this node at the origin, so .position is
	# already world. Underwater OMNI accents are deliberately EXCLUDED: the
	# water shader assumes the lamp centroid sits above the surface plane.
	var c := Vector3.ZERO
	var n := 0
	for entry in _chan_lights:
		c += (entry["light"] as SpotLight3D).position
		n += 1
	if n == 0:
		for entry in _accent_lights: # no bar channels: fall back to underwater accents
			c += (entry["light"] as SpotLight3D).position
			n += 1
	if n > 0:
		_lamp_pos = c / float(n)
	print("[aqualight] channels=%d accents=%d chip_mats=%d lamp_pos=%s" % [_chan_lights.size(), _accent_lights.size(), _chip_mats.size(), _lamp_pos])

# ---------------------------------------------------------------- public API (tech_ui.gd)
func set_lights_enabled(on: bool) -> void:
	_master_on = on

func set_moonlight(on: bool) -> void:
	_moon = on

func is_lights_enabled() -> bool:
	return _master_on

func is_moonlight() -> bool:
	return _moon

## Current blended rig output (for coupling and debug).
func out_color() -> Color:
	return _out_color

func out_energy() -> float:
	return _out_energy

func register_water(mat: ShaderMaterial) -> void:
	_water_mat = mat

func register_sand(mat: ShaderMaterial) -> void:
	_sand_mat = mat

func register_env(env: Environment) -> void:
	_env = env

# ---------------------------------------------------------------- anchor scan
func _scan_anchors() -> Dictionary:
	## Returns {channels: {key -> PackedVector3Array}, omnis: PackedVector3Array}
	var channels := {}
	var omnis := PackedVector3Array()
	var root := glb_root if glb_root != null else self
	_walk(root, channels, omnis)
	return {"channels": channels, "omnis": omnis}

func _walk(n: Node, channels: Dictionary, omnis: PackedVector3Array) -> void:
	if n is Node3D and n != glb_root:
		var nm := String(n.name)
		# Anchor naming: A_LED_cool_00 / B_OMNI_2 (proto prefix stripped,
		# trailing numeric index removed).
		if nm.length() > 2 and (nm.begins_with("A_") or nm.begins_with("B_")):
			var body := nm.substr(2)
			var us := body.split("_")
			if us.size() >= 2 and us[0] == "LED":
				var key := String(us[1])
				var arr: PackedVector3Array = channels.get(key, PackedVector3Array())
				arr.append(_world_pos(n))
				channels[key] = arr
			elif us[0] == "OMNI":
				omnis.append(_world_pos(n))
	for c in n.get_children():
		_walk(c, channels, omnis)

## Deterministic world position without relying on lazy global_transform
## propagation: compose child->root transforms manually.
func _world_pos(n: Node3D) -> Vector3:
	var acc := Transform3D.IDENTITY
	var cur: Node = n
	while cur is Node3D and cur != glb_root:
		acc = (cur as Node3D).transform * acc
		cur = cur.get_parent()
	if glb_root != null:
		acc = glb_root.transform * acc
	return acc.origin

# ---------------------------------------------------------------- rig build
func _role_for_channel(key: String) -> Dictionary:
	## {kelvin: float, energy: float} per anchor channel name.
	if key == "cool":
		return {"kelvin": KELVIN_MAIN, "energy": E_MAIN}
	if key.begins_with("warm"):
		return {"kelvin": KELVIN_WARM, "energy": E_WARM}
	return {"kelvin": KELVIN_NEUTRAL, "energy": E_WALL}  # B wall washers

func _build_channel_lights(anchors: Dictionary) -> void:
	var channels: Dictionary = anchors["channels"]
	var keys := channels.keys()
	keys.sort()
	for i in keys.size():
		var pts: PackedVector3Array = channels[keys[i]]
		var c := Vector3.ZERO
		for p in pts:
			c += p
		c /= float(pts.size())
		var spec := _role_for_channel(String(keys[i]))
		var l := _make_down_spot(c, float(spec["energy"]), CHANNEL_RANGE, 80.0)
		_chan_lights.append({"light": l, "kelvin": float(spec["kelvin"]), "energy": float(spec["energy"])})

func _build_underwater_accents(anchors: Dictionary) -> void:
	var pts: PackedVector3Array = anchors["omnis"]
	if pts.is_empty():
		return
	for p in pts:
		var l := _make_down_spot(p, E_ACCENT, UNDERWATER_RANGE, 82.0)
		_accent_lights.append({"light": l})

func _make_down_spot(pos: Vector3, rel_energy: float, reach: float, angle: float) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.position = pos
	# SpotLight3D emits along local -Z; aim it down through the diffuser.
	l.rotation.x = deg_to_rad(-90.0)
	l.light_energy = rel_energy * MASTER_ENERGY
	l.spot_range = reach
	l.spot_angle = angle
	l.spot_angle_attenuation = 0.35
	l.light_volumetric_fog_energy = 0.08
	l.shadow_enabled = false
	add_child(l)
	return l

func _collect_chip_materials() -> void:
	if glb_root == null:
		return
	var mis: Array = []
	_collect_mesh_glbs(glb_root, mis)
	var seen := {}
	for m in mis:
		var am := (m as MeshInstance3D).mesh as ArrayMesh
		if am == null:
			continue
		for si in am.get_surface_count():
			var mat: Material = am.surface_get_material(si)
			if mat == null or not (mat is StandardMaterial3D):
				continue
			var rn := String(mat.resource_name)
			if not MAT_ROLE.has(rn):
				continue
			var key := str(mat.get_instance_id())
			if seen.has(key):
				continue
			seen[key] = true
			_chip_mats.append({"mat": mat, "role": String(MAT_ROLE[rn])})

func _collect_mesh_glbs(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_mesh_glbs(c, out)

# ---------------------------------------------------------------- color math
## Blackbody (Planckian locus) approximation, Tanner Helland fit.
## Returns a linear-ish sRGB color normalized to max component 1.0.
static func kelvin_to_rgb(kelvin: float) -> Color:
	var t := clampf(kelvin, 1000.0, 40000.0) / 100.0
	var r: float
	var g: float
	var b: float
	if t <= 66.0:
		r = 255.0
		g = 99.4708025861 * log(t) - 161.1195681661
		if t <= 19.0:
			b = 0.0
		else:
			b = 138.5177312231 * log(t - 10.0) - 305.0447927307
	else:
		r = 329.698727446 * pow(t - 60.0, -0.1332047592)
		g = 288.1221695283 * pow(t - 60.0, -0.0755148492)
		b = 255.0
	var c := Color(clampf(r, 0.0, 255.0) / 255.0, clampf(g, 0.0, 255.0) / 255.0, clampf(b, 0.0, 255.0) / 255.0)
	var mx := maxf(c.r, maxf(c.g, c.b))
	if mx > 0.0:
		c = Color(c.r / mx, c.g / mx, c.b / mx, 1.0)
	return c

# ---------------------------------------------------------------- process
func _process(delta: float) -> void:
	# Smooth mode + master fades (real fixtures ramp; nothing snaps).
	var target := 1.0 if _master_on else 0.0
	_master_level = lerpf(_master_level, target, clampf(delta * 3.0, 0.0, 1.0))
	var moon_target := 1.0 if _moon else 0.0
	_moon_level = lerpf(_moon_level, moon_target, clampf(delta * 1.5, 0.0, 1.0))

	# Blended output color: day white mix fading to the deep-blue night channel.
	var day_color := _day_mix_color()
	var out := day_color.lerp(MOON_COLOR, _moon_level)
	# Moon mode is absolute: at full moon the rig outputs MOON_ENERGY of day master.
	var level := MASTER_ENERGY * _master_level * lerpf(1.0, MOON_ENERGY, _moon_level)
	_out_color = out
	_out_energy = level

	for entry in _chan_lights:
		var l := entry["light"] as SpotLight3D
		var col: Color = kelvin_to_rgb(float(entry["kelvin"]))
		l.light_color = col.lerp(MOON_COLOR, _moon_level)
		# Warm channels dim out in moon mode like a real night mode.
		var role_e := float(entry["energy"])
		var fade := lerpf(1.0, MOON_ENERGY, _moon_level)
		if entry["kelvin"] < 4000.0:
			fade *= MOON_ENERGY  # warm channels go extra-dim in moon mode
		l.light_energy = role_e * MASTER_ENERGY * _master_level * fade
	for entry in _accent_lights:
		var l2 := entry["light"] as SpotLight3D
		l2.light_color = Color(0.35, 0.55, 1.0).lerp(MOON_COLOR, _moon_level)
		l2.light_energy = E_ACCENT * MASTER_ENERGY * _master_level * lerpf(1.0, MOON_ENERGY * 2.0, _moon_level)

	# GLB emissive chips follow the real lights (no independent drift).
	for entry in _chip_mats:
		var mat := entry["mat"] as StandardMaterial3D
		var role := String(entry["role"])
		var chip := _chip_color(role).lerp(MOON_COLOR, _moon_level)
		mat.emission = chip * clampf(_master_level * lerpf(1.0, MOON_ENERGY * 6.0, _moon_level), 0.0, 1.0)

	_push_coupling()

func _day_mix_color() -> Color:
	## Weighted average of the day channel spectra (white-dominant).
	var main := kelvin_to_rgb(KELVIN_MAIN)
	var warm := kelvin_to_rgb(KELVIN_WARM)
	var w_main := E_MAIN
	var w_warm := E_WARM * 2.0  # two warm channels
	var w := w_main + w_warm
	return Color(
		(main.r * w_main + warm.r * w_warm) / w,
		(main.g * w_main + warm.g * w_warm) / w,
		(main.b * w_main + warm.b * w_warm) / w, 1.0)

func _chip_color(role: String) -> Color:
	if role == "main":
		return kelvin_to_rgb(KELVIN_MAIN)
	return kelvin_to_rgb(KELVIN_WARM)

func _push_coupling() -> void:
	## Drive every coupled asset from the rig's current spectrum + level.
	if _water_mat:
		_water_mat.set_shader_parameter("lamp_color", Color(_out_color.r, _out_color.g, _out_color.b, 1.0))
		_water_mat.set_shader_parameter("lamp_energy", _out_energy)
		_water_mat.set_shader_parameter("lamp_pos", _lamp_pos)
	if _sand_mat:
		_sand_mat.set_shader_parameter("caustic_color", Color(
			0.6 + 0.4 * _out_color.r, 0.6 + 0.4 * _out_color.g, 0.6 + 0.4 * _out_color.b, 1.0))
		# The old exposed sand floor is now covered by the Iwagumi carpet.
		# Disable floor caustics so thin foliage gaps do not become white streaks.
		_sand_mat.set_shader_parameter("caustic_strength", 0.0)
	if _env:
		var fog_e := Color(0.008, 0.02, 0.025, 1.0)
		_env.volumetric_fog_emission = Color(
			fog_e.r + _out_color.r * _out_energy * 0.05,
			fog_e.g + _out_color.g * _out_energy * 0.05,
			fog_e.b + _out_color.b * _out_energy * 0.05, 1.0)
