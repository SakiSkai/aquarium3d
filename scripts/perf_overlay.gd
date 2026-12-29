extends CanvasLayer
## Toggleable performance overlay (P key). Visible by default on startup.
## - FPS: frame counter refreshed every 0.5 s.
## - 0.1% low FPS: mean FPS of the worst 0.1% frame deltas over a 3600-frame
##   ring (~60 s window at 60 fps).
## - VRAM (this process only):
##   * Windows: the "GPU Process Memory" performance-counter object (PDH),
##     queried via typeperf and matched against OS.get_process_id().
##     nvidia-smi CANNOT report per-process memory under the WDDM driver
##     model (every process shows [N/A]), so PDH is the primary source.
##   * Fallback / non-Windows: nvidia-smi --query-compute-apps (works under
##     TCC mode and on Linux).
##   Polling runs on ONE persistent background thread, joined in
##   _exit_tree() (clean shutdown, no leaked objects).

const RING_SIZE := 3600
const MIN_FRAMES := 600
const VRAM_POLL_INTERVAL := 2.0
## Give up only after this many consecutive failed polls, so a slow first
## reading (GPU context not yet registered) doesn't kill the feature.
const VRAM_MAX_FAILURES := 5
const SMI_ARGS := ["--query-compute-apps=pid,process_name,used_memory", "--format=csv,noheader,nounits"]
## Windows PDH counter: per-process dedicated GPU memory. The (*) wildcard in
## the instance expands to every GPU-using process on the machine.
const PDH_COUNTER := r"\GPU Process Memory(*)\Dedicated Usage"

var _fps_label: Label
var _low_label: Label
var _vram_label: Label

# fps counting
var _frames := 0
var _fps_accum := 0.0
var _low_accum := 0.0

# 0.1% low ring buffer (fixed-size Array ring)
var _ring: Array = []
var _ring_idx := 0
var _ring_count := 0

# vram state (shared with the poll thread)
var _vram_mutex := Mutex.new()
var _vram_mib := -1.0 # -1 = no valid reading yet
var _vram_available := true # a poll backend is still producing readings
var _vram_failures := 0 # consecutive failed polls
var _vram_stop := false # set on shutdown; the worker thread checks it
var _vram_thread: Thread
var _vram_thread_started := false
var _my_pid := 0

func _ready() -> void:
	layer = 11
	_my_pid = OS.get_process_id()
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.03, 0.05, 0.45)
	style.set_content_margin_all(6.0)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	panel.add_theme_stylebox_override("panel", style)
	# top-right corner with a 12 px margin, growing inward (down-left)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_END
	panel.offset_left = -12.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	panel.offset_bottom = 12.0
	add_child(panel)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	panel.add_child(box)

	_fps_label = _make_label("FPS --")
	_low_label = _make_label("0.1% LOW --")
	_vram_label = _make_label("VRAM --")
	box.add_child(_fps_label)
	box.add_child(_low_label)
	box.add_child(_vram_label)

	_ring.resize(RING_SIZE)
	for i in RING_SIZE:
		_ring[i] = 0.0

	# shown by default on startup
	show_overlay()

func _make_label(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color(0.7, 0.85, 0.75))
	return l

# ---------------------------------------------------------------- public API
func toggle() -> void:
	if visible:
		hide_overlay()
	else:
		show_overlay()

func show_overlay() -> void:
	visible = true
	_start_vram_poll()

func hide_overlay() -> void:
	visible = false

# ---------------------------------------------------------------- input (P)
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.keycode == KEY_P and k.pressed and not k.echo:
			toggle()
			get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- frame stats
func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	# --- FPS: count frames, refresh every 0.5 s (counters reset even while
	# hidden, so the first visible reading is a real 0.5 s window average)
	_frames += 1
	_fps_accum += delta
	if _fps_accum >= 0.5:
		var fps := roundi(float(_frames) / _fps_accum)
		_frames = 0
		_fps_accum = 0.0
		if visible:
			_fps_label.text = "FPS %d" % fps
	# --- 0.1% low: fixed-size ring of the last 3600 frame deltas
	_ring[_ring_idx] = delta
	_ring_idx = (_ring_idx + 1) % RING_SIZE
	_ring_count = mini(_ring_count + 1, RING_SIZE)
	_low_accum += delta
	if _low_accum >= 1.0:
		_low_accum = 0.0
		if visible:
			_update_low_label()
	if visible:
		_update_vram_label()

func _update_low_label() -> void:
	if _ring_count < MIN_FRAMES:
		_low_label.text = "0.1% LOW —"
		return
	# Gather ONLY the filled part of the ring, oldest -> newest.
	# (Before the ring wraps, filled samples occupy [0, _ring_count); the
	# remaining slots are untouched 0.0 fillers and must not be averaged in.)
	var samples: Array = []
	if _ring_count < RING_SIZE:
		samples = _ring.slice(0, _ring_count)
	else:
		samples = _ring.slice(_ring_idx) # oldest part
		samples.append_array(_ring.slice(0, _ring_idx))
	samples.sort() # ascending; the worst (largest) deltas end up last
	# worst 0.1% of the window, at least one sample
	var worst_n := maxi(1, int(float(samples.size()) * 0.001))
	var sum := 0.0
	for i in range(samples.size() - worst_n, samples.size()):
		sum += float(samples[i])
	var avg_delta := sum / float(worst_n)
	if avg_delta > 0.0:
		_low_label.text = "0.1%% LOW %d" % roundi(1.0 / avg_delta)
	else:
		_low_label.text = "0.1% LOW —"

func _update_vram_label() -> void:
	if not _is_vram_available():
		_vram_label.visible = false
		return
	_vram_mutex.lock()
	var mib := _vram_mib
	_vram_mutex.unlock()
	if mib < 0.0:
		_vram_label.text = "VRAM --"
	elif mib > 2048.0:
		_vram_label.text = "VRAM %.1f GiB" % (mib / 1024.0)
	else:
		_vram_label.text = "VRAM %d MiB" % roundi(mib)

# ---------------------------------------------------------------- vram polling (persistent thread)
## One worker thread polls every 2 s while the overlay has been shown at
## least once. It checks _vram_stop between short sleeps and is joined in
## _exit_tree(), so shutdown is clean and nothing leaks.
func _exit_tree() -> void:
	_vram_stop = true
	if _vram_thread_started:
		_vram_thread.wait_to_finish()
	_vram_thread_started = false

func _start_vram_poll() -> void:
	if _vram_thread_started or not _is_vram_available():
		return
	_vram_thread_started = true
	_vram_thread = Thread.new()
	var err := _vram_thread.start(_vram_poll_loop)
	if err != OK:
		_vram_thread_started = false
		_mark_vram_unavailable()

func _vram_poll_loop() -> void:
	# runs on a background thread; never touch scene nodes here
	while not _vram_stop:
		_poll_vram_once()
		if not _is_vram_available() or _vram_stop:
			break
		# sleep in short chunks so shutdown stays responsive
		var slept := 0.0
		while slept < VRAM_POLL_INTERVAL and not _vram_stop:
			OS.delay_msec(50)
			slept += 0.05

func _poll_vram_once() -> void:
	var mib := -1.0
	if OS.get_name() == "Windows":
		mib = _query_pdh_vram_mib()
		if mib < 0.0:
			# TCC-mode drivers / missing counters: try the NVIDIA query
			mib = _query_nvidia_smi_mib()
	else:
		mib = _query_nvidia_smi_mib()
	_vram_mutex.lock()
	if mib >= 0.0:
		_vram_mib = mib
		_vram_failures = 0
	else:
		_vram_failures += 1
		if _vram_failures >= VRAM_MAX_FAILURES:
			_vram_available = false
	_vram_mutex.unlock()

# ---------------------------------------------------- backend: Windows PDH
## Queries the per-process GPU memory performance counter via typeperf and
## sums every instance belonging to our own PID. Returns MiB, or -1 on any
## failure (missing typeperf, localized counter names, parse errors...).
func _query_pdh_vram_mib() -> float:
	var out: Array = []
	var err := OS.execute("typeperf", [PDH_COUNTER, "-sc", "1"], out, true)
	if err != OK:
		return -1.0
	return _parse_typeperf(out)

func _parse_typeperf(out: Array) -> float:
	# typeperf CSV: one header line "(PDH-CSV 4.0)","<counter path>",...
	# followed by one line per sample: "<timestamp>","<value>",...
	# Instance names look like: pid_1234_luid_0x00000000_0x0000DB1A_phys_0
	var pid_marker := "pid_%d_" % _my_pid
	var cols: Array = [] # header column indexes holding OUR process's memory
	for chunk in out:
		for line in String(chunk).split("\n"):
			var l := line.strip_edges()
			if l.is_empty():
				continue
			if l.begins_with("\"(PDH-CSV"):
				var fields := _split_csv_row(l)
				for i in range(1, fields.size()):
					if pid_marker in fields[i]:
						cols.append(i)
				if cols.is_empty():
					# our process has no GPU entry yet (or counters absent)
					return -1.0
				continue
			if not cols.is_empty():
				# first CSV data row: timestamp + one value per column
				var fields := _split_csv_row(l)
				var total := 0.0
				var found := false
				for c in cols:
					if c < fields.size():
						total += float(fields[c])
						found = true
				if found:
					return total / (1024.0 * 1024.0)
				return -1.0
	return -1.0

func _split_csv_row(line: String) -> Array:
	var fields: Array = []
	for f in line.split(",", false):
		fields.append(f.replace("\"", ""))
	return fields

# ---------------------------------------------------- backend: nvidia-smi
## Fallback for TCC-mode Windows drivers and non-Windows platforms.
## NOTE: under the WDDM driver model (default on Windows) this returns
## [N/A] for every process, which is exactly why PDH is preferred there.
func _query_nvidia_smi_mib() -> float:
	var out: Array = []
	var err := OS.execute("nvidia-smi", SMI_ARGS, out, true)
	if err != OK:
		return -1.0
	return _parse_smi(out)

func _parse_smi(out: Array) -> float:
	# rows: "pid, process_name, used_memory(MiB)"; output may be one blob or per-line
	var named := -1.0
	var rows := 0
	var first := -1.0
	for chunk in out:
		for line in String(chunk).split("\n"):
			var parts := line.strip_edges().split(",", false)
			if parts.size() < 3:
				continue
			var pname := parts[1].strip_edges().to_lower()
			var mib := float(String(parts[2]).strip_edges())
			if mib <= 0.0:
				continue # covers "[N/A]" (WDDM) and empty readings
			rows += 1
			if first < 0.0:
				first = mib
			if "aquarium" in pname:
				named = mib
	if named >= 0.0:
		return named
	if rows == 1:
		return first
	return -1.0

func _mark_vram_unavailable() -> void:
	_vram_mutex.lock()
	_vram_available = false
	_vram_mutex.unlock()

func _is_vram_available() -> bool:
	_vram_mutex.lock()
	var available := _vram_available
	_vram_mutex.unlock()
	return available
