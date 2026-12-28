extends Node
## Audio singleton (autoload "Audio"): fully procedural sound — no audio assets.
## - Underwater ambience: an 8 s loopable AudioStreamWAV pre-rendered at startup
##   (brown-noise water hum + random bubble blips).
## - Interaction sounds: rubber-duck quack and UI click, also synthesized WAVs.

const RATE := 22050

var _ambient_player: AudioStreamPlayer
var _ambient_on := true
var _quack: AudioStreamWAV
var _click: AudioStreamWAV

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ambience()
	_quack = _synth_quack()
	_click = _synth_click()

func shutdown() -> void:
	# Explicitly release every audio reference while the tree is still live, so the
	# audio driver has time to stop playback BEFORE ObjectDB teardown — otherwise the
	# shutdown race intermittently prints "2 ObjectDB instances were leaked at exit".
	if _ambient_player:
		_ambient_player.stop()
		_ambient_player.stream = null
	_ambient_player = null
	_quack = null
	_click = null
	for c in get_children():
		if c is AudioStreamPlayer:
			(c as AudioStreamPlayer).stop()
			(c as AudioStreamPlayer).stream = null

func _exit_tree() -> void:
	shutdown()

# ---------------------------------------------------------------- public API
func quack() -> void:
	_play_one(_quack, -4.0)

func click() -> void:
	_play_one(_click, -6.0)

func set_ambient(on: bool) -> void:
	_ambient_on = on
	if _ambient_player:
		_ambient_player.volume_db = -8.0 if on else -80.0

func is_ambient_on() -> bool:
	return _ambient_on

# ---------------------------------------------------------------- ambience loop
func _build_ambience() -> void:
	var dur := 8.0
	var n := int(RATE * dur)
	# brown-noise water hum with a slow periodic LFO (3 cycles per loop = seamless)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var brown := 0.0
	for i in n:
		var t := float(i) / RATE
		var white := randf_range(-1.0, 1.0)
		brown = (brown + white * 0.05) * 0.995
		var lfo := 0.65 + 0.35 * sin(TAU * t / dur * 3.0)
		buf[i] = brown * 1.2 * lfo * 0.14
	# bubble blips scattered over the loop (wrap-around at the seam)
	for b_i in range(70):
		var start := int(randf() * float(n))
		var blip_n := int(randf_range(0.04, 0.13) * RATE)
		var f0 := randf_range(160.0, 460.0)
		var amp := randf_range(0.06, 0.22)
		var ph := 0.0
		for j in blip_n:
			var u := float(j) / float(blip_n)
			var f := lerpf(f0, f0 * 2.8, u)
			ph = fmod(ph + TAU * f / RATE, TAU * 64.0)
			var env := 1.0 - u
			buf[(start + j) % n] += sin(ph) * amp * env * env
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	for i in n:
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var wav := _wav(bytes, n)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.stream = wav
	_ambient_player.volume_db = -8.0
	add_child(_ambient_player)
	_ambient_player.play()

# ---------------------------------------------------------------- synthesized SFX
func _synth_quack() -> AudioStreamWAV:
	# nasal rubber-duck quack: f0 glide with harmonic stack + fast decay
	var dur := 0.24
	var n := int(RATE * dur)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := t / dur
		var f := lerpf(540.0, 230.0, pow(u, 0.7))
		phase = fmod(phase + TAU * f / RATE, TAU)
		var s := 0.0
		for h in range(1, 9):
			s += sin(phase * float(h)) / pow(float(h), 1.15)
		var env := exp(-7.0 * u) * smoothstep(0.0, 0.015, t)
		var wob := 0.8 + 0.2 * sin(TAU * 27.0 * t)
		var v := s * env * wob * 0.3
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	return _wav(bytes, n)

func _synth_click() -> AudioStreamWAV:
	# tiny UI tick: short sine tick with fast decay
	var dur := 0.03
	var n := int(RATE * dur)
	var bytes := PackedByteArray()
	bytes.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var u := t / dur
		phase = fmod(phase + TAU * 1700.0 / RATE, TAU)
		var v := sin(phase) * exp(-18.0 * u) * 0.4
		bytes.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	return _wav(bytes, n)

func _wav(bytes: PackedByteArray, frames: int) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	return wav

func _play_one(stream: AudioStreamWAV, vol_db: float) -> void:
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = vol_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()