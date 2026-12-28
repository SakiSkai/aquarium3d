extends CanvasLayer
## VHS-style pause overlay, built entirely in code.
##
## Layers (top of screen stack):
##   1. TextureRect  — snapshot of the last rendered 3D frame, treated by
##                     shaders/vhs_freeze.gdshader (scanlines, tape grain,
##                     tracking tears, head-switching noise).
##   2. Logo          — huge "PAUSED" label + a drawn play triangle
##                     (▶ U+25B6 is missing from the default font, so it is
##                     a draw_polygon), both treated by shaders/vhs_text.gdshader.
##
## The layer runs in PROCESS_MODE_ALWAYS so its jitter/flicker animation keeps
## going while the scene tree is paused. No DOF / blur / vignette / chromatic
## aberration anywhere (hard project rule).

const FREEZE_SHADER := preload("res://shaders/vhs_freeze.gdshader")
const TEXT_SHADER := preload("res://shaders/vhs_text.gdshader")

const LOGO_FONT_SIZE := 170
const LOGO_COLOR := Color(0.93, 0.96, 1.0)
const LOGO_OUTLINE := Color(0.0, 0.0, 0.02, 0.9)

var _freeze_rt: TextureRect
var _logo: HBoxContainer
var _jitter_left := 0
var _acc := 0.0
var _last_screen_size := Vector2.ZERO

# --- play triangle (default font has no ▶ glyph, so draw one) ---
class TriangleLogo extends Control:
	var fill: Color = LOGO_COLOR
	func _draw() -> void:
		var h := size.y
		draw_polygon(PackedVector2Array([
			Vector2(0, 0),
			Vector2(0, h),
			Vector2(size.x, h * 0.5),
		]), PackedColorArray([fill]))

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	visible = false
	_build()
	(_freeze_rt.material as ShaderMaterial).set_shader_parameter("tape_noise", bake_tape_noise())
	_sync_screen_size()

func _build() -> void:
	# Frozen frame snapshot
	_freeze_rt = TextureRect.new()
	_freeze_rt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_freeze_rt.stretch_mode = TextureRect.STRETCH_SCALE
	_freeze_rt.material = ShaderMaterial.new()
	(_freeze_rt.material as ShaderMaterial).shader = FREEZE_SHADER
	add_child(_freeze_rt)

	# PAUSED ▶ logo, centered
	_logo = HBoxContainer.new()
	_logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_logo.alignment = BoxContainer.ALIGNMENT_CENTER
	_logo.add_theme_constant_override("separation", 56)
	add_child(_logo)

	var text_mat := ShaderMaterial.new()
	text_mat.shader = TEXT_SHADER

	var label := Label.new()
	label.text = "PAUSED"
	label.add_theme_font_size_override("font_size", LOGO_FONT_SIZE)
	label.add_theme_color_override("font_color", LOGO_COLOR)
	label.add_theme_color_override("font_outline_color", LOGO_OUTLINE)
	label.add_theme_constant_override("outline_size", 12)
	label.material = text_mat
	_logo.add_child(label)

	var tri := TriangleLogo.new()
	tri.fill = LOGO_COLOR
	tri.custom_minimum_size = Vector2(LOGO_FONT_SIZE * 0.62, LOGO_FONT_SIZE * 0.78)
	tri.material = text_mat
	_logo.add_child(tri)

func show_frame(frozen: Texture2D) -> void:
	_freeze_rt.texture = frozen
	_jitter_left = 0
	_acc = 0.0
	_logo.position = Vector2.ZERO
	visible = true

func hide_frame() -> void:
	visible = false
	_freeze_rt.texture = null

## Pushes the real viewport size into the screen-space shader uniforms.
func _sync_screen_size() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var s := Vector2(vp.get_visible_rect().size)
	if s == _last_screen_size or s == Vector2.ZERO:
		return
	_last_screen_size = s
	for node in [_freeze_rt, _logo.get_child(0), _logo.get_child(1)]:
		if node is CanvasItem and (node as CanvasItem).material is ShaderMaterial:
			((node as CanvasItem).material as ShaderMaterial).set_shader_parameter("screen_size", s)


# Tracks the tape: occasional horizontal jitter spikes on the logo while paused.
func _process(_delta: float) -> void:
	if not visible:
		return
	_acc += _delta
	if _acc < 1.0 / 24.0: # step the logo jitter on the cinematic 24 fps clock
		return
	_acc = 0.0
	_jitter_left -= 1
	if _jitter_left <= 0:
		_jitter_left = randi_range(2, 14)
		var spike := randf() < 0.18
		_logo.position.x = randf_range(-16.0, 16.0) if spike else randf_range(-2.5, 2.5)

## Bakes a tileable tape grain texture at startup: per-pixel luminance grain,
## sparse chroma speckle and occasional bright head-switch rows. White noise is
## statistically identical under any offset, so scrolling it never shows a seam.
static func bake_tape_noise(res := 512) -> ImageTexture:
	var img := Image.create_empty(res, res, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for y in res:
		# A few rows get a brightness boost: head-switch streak lines
		var boost := 0.0
		if rng.randf() < 0.015:
			boost = rng.randf_range(0.2, 0.5)
		for x in res:
			var lum := clampf(0.3 + 0.55 * rng.randf() + boost, 0.0, 1.0)
			var col := Color(lum, lum, lum, 1.0)
			if rng.randf() < 0.003: # chroma speckle
				col = Color(1.0, lum * 0.35, lum * 0.35, 1.0) if rng.randf() < 0.5 else Color(lum * 0.35, 1.0, lum * 0.35, 1.0)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)