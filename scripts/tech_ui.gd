extends CanvasLayer
## Compact tech-demo toggle strip: small buttons top-left + number-key hotkeys.
## main.gd calls setup() before add_child(); the strip is built in _ready().
## Every Button has FOCUS_NONE so Tab stays the game's camera-cycle key.

const HINT_ALL := "Wheel zoom · RMB look · MMB pan · WASD fly · Ctrl/Alt speed · Space/Shift up/down · R reset · Tab cycle cam (free/duck/fish) · ←/→ fish · P perf overlay · ESC pause · F12 screenshot · 1-5 toggles"

var _env: Environment
var _lights: Node
var _rt_controller: Node
var _mode_btn: Button
var _glow_btn: Button
var _fog_btn: Button
var _snd_btn: Button
var _rt_btn: Button
var _hotkeys: Dictionary = {}

func setup(env: Environment, lights: Node, rt_controller: Node = null) -> void:
	_env = env
	_lights = lights
	_rt_controller = rt_controller

func _ready() -> void:
	layer = 10
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.05, 0.45)
	style.set_content_margin_all(6.0)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	panel.add_theme_stylebox_override("panel", style)
	panel.position = Vector2(12, 12)
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)

	# row 1: the four toggles, tight together
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	box.add_child(row)

	if _lights != null:
		_mode_btn = _make_btn(_mode_text(), _on_mode, "1  Cycle light mode (day / moonlight)")
		row.add_child(_mode_btn)
	_glow_btn = _make_btn(_glow_text(), _on_glow, "2  Toggle glow / bloom")
	row.add_child(_glow_btn)
	_fog_btn = _make_btn(_fog_text(), _on_fog, "3  Toggle volumetric god-ray fog")
	row.add_child(_fog_btn)
	_snd_btn = _make_btn(_snd_text(), _on_ambient, "4  Toggle ambient sound")
	row.add_child(_snd_btn)
	_rt_btn = _make_btn(_rt_text(), _on_ray_tracing, "5  Toggle hybrid hardware ray tracing")
	_rt_btn.disabled = not _rt_supported()
	if not _rt_supported():
		_rt_btn.tooltip_text = "Hardware ray tracing is unavailable on this GPU."
	row.add_child(_rt_btn)

	_hotkeys[KEY_1] = _on_mode
	_hotkeys[KEY_2] = _on_glow
	_hotkeys[KEY_3] = _on_fog
	_hotkeys[KEY_4] = _on_ambient
	_hotkeys[KEY_5] = _on_ray_tracing

	# row 2: tiny help button listing every control
	var help_row := HBoxContainer.new()
	help_row.add_theme_constant_override("separation", 2)
	box.add_child(help_row)
	var help := _make_btn("? help", func() -> void: pass, HINT_ALL)
	help_row.add_child(help)
	# row 3: small always-visible keybind documentation
	var keys := Label.new()
	keys.text = "Tab cam · ←/→ fish · WASD fly · Space/Shift up·down\nCtrl boost · Alt precise · wheel zoom · RMB look · MMB pan\nR reset · 1-5 toggles · P perf · ESC pause · F12 shot"
	keys.add_theme_font_size_override("font_size", 8)
	keys.add_theme_color_override("font_color", Color(0.5, 0.58, 0.68, 0.9))
	box.add_child(keys)

# ---------------------------------------------------------------- widget helper
func _make_btn(txt: String, cb: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE # Tab must never be eaten by UI focus
	b.tooltip_text = tip
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.07, 0.11, 0.17, 0.9)
	normal.set_content_margin_all(4.0)
	normal.corner_radius_top_left = 3
	normal.corner_radius_top_right = 3
	normal.corner_radius_bottom_left = 3
	normal.corner_radius_bottom_right = 3
	b.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.12, 0.18, 0.26, 0.95)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.pressed.connect(cb)
	return b

# ---------------------------------------------------------------- state labels
func _mode_text() -> String:
	var moon := false
	if _lights != null:
		moon = _lights.is_moonlight()
	return "☾ MOON" if moon else "☀ DAY"

func _glow_text() -> String:
	var on := _env != null and _env.glow_enabled
	return "GLOW: " + ("ON" if on else "OFF")

func _fog_text() -> String:
	var on := _env != null and _env.volumetric_fog_enabled
	return "FOG: " + ("ON" if on else "OFF")

func _snd_text() -> String:
	return "SND: " + ("ON" if Audio.is_ambient_on() else "OFF")

func _rt_supported() -> bool:
	return _rt_controller != null and _rt_controller.has_method("is_ray_tracing_supported") and _rt_controller.is_ray_tracing_supported()

func _rt_text() -> String:
	var on: bool = _rt_controller != null and _rt_controller.has_method("is_ray_tracing_enabled") and _rt_controller.is_ray_tracing_enabled()
	return "RT: " + ("ON" if on else "OFF")

# ---------------------------------------------------------------- toggle handlers
func _on_mode() -> void:
	if _lights == null:
		return
	_lights.call("set_moonlight", not _lights.is_moonlight())
	Audio.click()
	if _mode_btn:
		_mode_btn.text = _mode_text()

func _on_glow() -> void:
	if _env == null:
		return
	_env.glow_enabled = not _env.glow_enabled
	Audio.click()
	if _glow_btn:
		_glow_btn.text = _glow_text()

func _on_fog() -> void:
	if _env == null:
		return
	_env.volumetric_fog_enabled = not _env.volumetric_fog_enabled
	Audio.click()
	if _fog_btn:
		_fog_btn.text = _fog_text()

func _on_ambient() -> void:
	Audio.set_ambient(not Audio.is_ambient_on())
	Audio.click()
	if _snd_btn:
		_snd_btn.text = _snd_text()

func _on_ray_tracing() -> void:
	if not _rt_supported():
		return
	_rt_controller.call("set_ray_tracing_enabled", not _rt_controller.is_ray_tracing_enabled())
	Audio.click()
	if _rt_btn:
		_rt_btn.text = _rt_text()

# ---------------------------------------------------------------- hotkeys 1-4
func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return # pause overlay owns input while paused
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		match k.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				var cb: Callable = _hotkeys.get(k.keycode)
				if cb.is_valid():
					cb.call()
					get_viewport().set_input_as_handled()
