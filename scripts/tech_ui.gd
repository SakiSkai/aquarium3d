extends CanvasLayer
## Tech-demo toggle panel: on-screen switches + number-key hotkeys.
## main.gd calls setup() before add_child(); the panel is built in _ready().

var _env: Environment
var _lights: Node
var _mode_btn: Button
var _checks: Dictionary = {}

func setup(env: Environment, lights: Node) -> void:
	_env = env
	_lights = lights

func _ready() -> void:
	layer = 10
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.05, 0.72)
	style.set_content_margin_all(10.0)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	panel.add_theme_stylebox_override("panel", style)
	panel.position = Vector2(12, 12)
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)

	var title := Label.new()
	title.text = "AQUARIUM TECH DEMO"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))
	box.add_child(title)

	if _lights != null:
		# Unified day/moonlight mode cycle button (replaces the old
		# separate on/off + moonlight checkboxes).
		_mode_btn = Button.new()
		var bstyle := StyleBoxFlat.new()
		bstyle.bg_color = Color(0.07, 0.11, 0.17, 0.95)
		bstyle.set_content_margin_all(6.0)
		bstyle.corner_radius_top_left = 4
		bstyle.corner_radius_top_right = 4
		bstyle.corner_radius_bottom_left = 4
		bstyle.corner_radius_bottom_right = 4
		_mode_btn.add_theme_stylebox_override("normal", bstyle)
		_mode_btn.add_theme_font_size_override("font_size", 13)
		_mode_btn.text = _mode_text()
		_mode_btn.pressed.connect(_on_mode)
		box.add_child(_mode_btn)
		_checks["1"] = _mode_btn
		_checks["2"] = _mode_btn
	_add_switch(box, "3  Glow / bloom", _env.glow_enabled, _on_glow)
	_add_switch(box, "4  God-ray fog", _env.volumetric_fog_enabled, _on_fog)
	_add_switch(box, "5  Ambience sound", Audio.is_ambient_on(), _on_ambient)

	var hint := Label.new()
	hint.text = "Wheel zoom · RMB look · WASD fly · C duck-cam · F fish-cam · ←/→ fish · dbl-click focus · R reset · ESC pause · F12 shot · 1/2 day-moon cycle · 3-5 toggles"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.55, 0.6, 0.65))
	box.add_child(hint)

func _add_switch(parent: Control, label: String, pressed: bool, cb: Callable) -> void:
	var c := CheckBox.new()
	c.text = label
	c.button_pressed = pressed
	c.toggled.connect(cb)
	c.toggled.connect(func(_p: bool) -> void: Audio.click())
	c.add_theme_font_size_override("font_size", 13)
	parent.add_child(c)
	# route number-key hotkeys to the checkbox
	_checks[label.substr(0, 1)] = c

# ---------------------------------------------------------------- toggle handlers
func _mode_text() -> String:
	var moon := false
	if _lights != null:
		moon = _lights.is_moonlight()
	return "1  Light mode: " + ("MOONLIGHT" if moon else "DAY")

func _on_mode() -> void:
	if _lights == null:
		return
	_lights.call("set_moonlight", not _lights.is_moonlight())
	if _mode_btn:
		_mode_btn.text = _mode_text()

func _on_glow(pressed: bool) -> void:
	_env.glow_enabled = pressed

func _on_fog(pressed: bool) -> void:
	_env.volumetric_fog_enabled = pressed

func _on_ambient(pressed: bool) -> void:
	Audio.set_ambient(pressed)

# ---------------------------------------------------------------- hotkeys 1-5
func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return # pause overlay owns input while paused
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		var idx := 0
		match k.keycode:
			KEY_1: idx = 1
			KEY_2: idx = 2
			KEY_3: idx = 3
			KEY_4: idx = 4
			KEY_5: idx = 5
			_: return
		var c = _checks.get(str(idx))
		if c is CheckBox:
			c.button_pressed = not c.button_pressed
			get_viewport().set_input_as_handled()
		elif c is Button:
			c.emit_signal("pressed")
			get_viewport().set_input_as_handled()