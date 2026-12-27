extends RefCounted
## Shared analytic wake ripples for surface disturbances (duck drift/quack,
## bubble pops). Ripples are stored as plain Dictionaries {x, z, t0, amp} in
## ONE array shared by reference between main.gd (owner/pruner/packer) and
## duck.gd (injector/sampler). The GLSL mirror lives in shaders/water.gdshader
## (wake_height) — keep the constants below and there in sync.

const MAX_RIPPLES := 24        # shader uniform array is MAX_RIPPLES * 4 floats
const LIFE := 2.4              # seconds until a ripple is considered dead
const SPEED := 0.25            # wavefront propagation speed, m/s
const K := 48.0                # spatial frequency, rad/m (wavelength ~13 cm)
const OMEGA := 12.0            # temporal frequency, rad/s (phase speed = OMEGA/K = SPEED)
const AGE_DECAY := 1.6         # exp(-age * AGE_DECAY)
const DIST_DECAY := 6.0        # exp(-d * DIST_DECAY)
const RING_SHARP := 40.0       # exp(-|d - front| * RING_SHARP)

static func add(ripples: Array, x: float, z: float, t: float, amp: float) -> void:
	ripples.append({"x": x, "z": z, "t0": t, "amp": amp})
	if ripples.size() > MAX_RIPPLES:
		ripples.pop_front()

static func prune(ripples: Array, t: float) -> void:
	var i := ripples.size() - 1
	while i >= 0:
		if t - float(ripples[i]["t0"]) > LIFE:
			ripples.remove_at(i)
		i -= 1

## Height contribution of all live ripples at world-space surface point p.
## Raw units: 1.0 ~= 3.5 mm (same scale as water.gdshader wave_height).
static func height_at(p: Vector2, t: float, ripples: Array) -> float:
	var h := 0.0
	for r in ripples:
		var age := t - float(r["t0"])
		if age <= 0.0 or age > LIFE:
			continue
		var d := p.distance_to(Vector2(float(r["x"]), float(r["z"])))
		var front := age * SPEED
		var ring := exp(-absf(d - front) * RING_SHARP)
		h += float(r["amp"]) * ring * sin(d * K - age * OMEGA) * exp(-age * AGE_DECAY) * exp(-d * DIST_DECAY)
	return h

## Flat pack for the water shader: MAX_RIPPLES * 4 floats (x, z, t0, amp),
## unused slots zeroed (amp == 0.0 skips them in GLSL).
static func pack(ripples: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(MAX_RIPPLES * 4)
	out.fill(0.0)
	for i in range(mini(ripples.size(), MAX_RIPPLES)):
		var r: Dictionary = ripples[i]
		out[i * 4 + 0] = float(r["x"])
		out[i * 4 + 1] = float(r["z"])
		out[i * 4 + 2] = float(r["t0"])
		out[i * 4 + 3] = float(r["amp"])
	return out

## Surface gradient (dh/dx, dh/dz) of the wake field, finite differences.
static func gradient_at(p: Vector2, t: float, ripples: Array) -> Vector2:
	var e := 0.004
	var hx := height_at(p + Vector2(e, 0), t, ripples) - height_at(p - Vector2(e, 0), t, ripples)
	var hy := height_at(p + Vector2(0, e), t, ripples) - height_at(p - Vector2(0, e), t, ripples)
	return Vector2(hx, hy) / (2.0 * e)