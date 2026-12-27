class_name FishMeshBuilder
extends RefCounted

# Builds a procedural fish mesh (body loft + fins) oriented with the nose at -Z
# (Godot forward convention). Vertex color R = dorsal factor, G = fin flag.

static func _v_profile(t: float) -> float:
	# Vertical half-height profile, t in [0,1] nose->tail. Ends at a small
	# caudal peduncle instead of pinching to zero.
	var s := sin(PI * clamp(0.02 + t * 0.96, 0.0, 1.0))
	var base := pow(max(s, 0.0), 0.7)
	return base * (1.0 - 0.55 * smoothstep(0.55, 1.0, t))

static func _h_profile(t: float) -> float:
	# Horizontal half-width profile (fish are laterally compressed).
	var s := sin(PI * clamp(0.02 + t * 0.96, 0.0, 1.0))
	var base := pow(max(s, 0.0), 0.55)
	return base * (1.0 - 0.7 * smoothstep(0.6, 1.0, t))

static func _z(t: float, L: float) -> float:
	return -L * 0.5 + t * L

static func build(cfg: Dictionary) -> ArrayMesh:
	var L: float = cfg.get("len", 0.05)
	var H: float = cfg.get("height", 0.02)
	var W: float = cfg.get("width", 0.012)
	var segs: int = cfg.get("segs", 30)
	var ring: int = cfg.get("ring", 12)

	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var tris := PackedInt32Array()

	# ---------- Body ----------
	var body_start := verts.size()
	# Nose cap center vertex.
	verts.push_back(Vector3(0, 0, -L * 0.5 - L * 0.02))
	uvs.push_back(Vector2(0.5, 0.0))
	cols.push_back(Color(0.75, 0.0, 0.0))
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var ry := H * _v_profile(t)
		var rx := W * _h_profile(t)
		var z := _z(t, L)
		for j in range(ring + 1):
			var theta := TAU * float(j) / float(ring)
			var d := 0.5 + 0.5 * cos(theta) # 1 at top, 0 at bottom
			verts.push_back(Vector3(rx * sin(theta), ry * cos(theta), z))
			uvs.push_back(Vector2(float(j) / float(ring), t))
			cols.push_back(Color(d, 0.0, 0.0))
	# Nose cap fan.
	for j in range(ring):
		tris.append_array(PackedInt32Array([body_start, body_start + 1 + j, body_start + 2 + j]))
	# Body tube.
	for i in range(segs):
		var r0 := body_start + 1 + i * (ring + 1)
		var r1 := r0 + (ring + 1)
		for j in range(ring):
			tris.append_array(PackedInt32Array([r0 + j, r1 + j, r1 + j + 1]))
			tris.append_array(PackedInt32Array([r0 + j, r1 + j + 1, r0 + j + 1]))

	# ---------- Dorsal fin ----------
	_fin_strip(verts, uvs, cols, tris, func(t: float) -> Vector3:
		var ry := H * _v_profile(t)
		return Vector3(0, ry * 0.9, _z(t, L)), func(t: float) -> Vector3:
		var ry := H * _v_profile(t)
		var h := H * 0.6 * pow(sin(PI * clamp((t - 0.3) / 0.42, 0.0, 1.0)), 1.1)
		return Vector3(0, ry * 0.9 + h, _z(t, L)), 0.3, 0.72, 8)

	# ---------- Anal fin ----------
	_fin_strip(verts, uvs, cols, tris, func(t: float) -> Vector3:
		var ry := H * _v_profile(t)
		return Vector3(0, -ry * 0.9, _z(t, L)), func(t: float) -> Vector3:
		var ry := H * _v_profile(t)
		var h := H * 0.3 * pow(sin(PI * clamp((t - 0.58) / 0.3, 0.0, 1.0)), 1.1)
		return Vector3(0, -ry * 0.9 - h, _z(t, L)), 0.58, 0.88, 7)

	# ---------- Caudal fin (vertical fan) ----------
	_caudal_fin(verts, uvs, cols, tris, L, H)

	# ---------- Pectoral fins ----------
	_pectoral_fins(verts, uvs, cols, tris, L, H, W)

	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_NORMAL] = _compute_normals(verts, tris)
	arrays[Mesh.ARRAY_INDEX] = tris
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# Two-row membrane strip between base(t) and tip(t) curves.
static func _fin_strip(verts: PackedVector3Array, uvs: PackedVector2Array,
		cols: PackedColorArray, tris: PackedInt32Array,
		base_fn: Callable, tip_fn: Callable,
		t0: float, t1: float, n: int) -> void:
	var start := verts.size()
	for i in range(n + 1):
		var t := lerpf(t0, t1, float(i) / float(n))
		var b: Vector3 = base_fn.call(t)
		var tp: Vector3 = tip_fn.call(t)
		verts.push_back(b)
		uvs.push_back(Vector2(float(i) / float(n), 0.0))
		cols.push_back(Color(0.5, 1.0, 0.0))
		verts.push_back(tp)
		uvs.push_back(Vector2(float(i) / float(n), 1.0))
		cols.push_back(Color(0.5, 1.0, 0.0))
	for i in range(n):
		var a := start + i * 2
		tris.append_array(PackedInt32Array([a, a + 1, a + 3]))
		tris.append_array(PackedInt32Array([a, a + 3, a + 2]))

static func _caudal_fin(verts: PackedVector3Array, uvs: PackedVector2Array,
		cols: PackedColorArray, tris: PackedInt32Array,
		L: float, H: float) -> void:
	var start := verts.size()
	var rays := 11
	var peduncle := H * _v_profile(1.0) * 2.2
	for k in range(rays + 1):
		var f := float(k) / float(rays)
		var phi := lerpf(-1.15, 1.15, f) # spread in YZ plane from +Z axis
		var inner := Vector3(0, peduncle * (f * 2.0 - 1.0) * 0.5, L * 0.47)
		var reach := L * 0.30 * (1.0 - 0.45 * pow(abs(phi) / 1.15, 1.5))
		var outer := Vector3(0, sin(phi) * reach, L * 0.47 + cos(phi) * reach)
		verts.push_back(inner)
		uvs.push_back(Vector2(f, 0.0))
		cols.push_back(Color(0.5, 1.0, 0.0))
		verts.push_back(outer)
		uvs.push_back(Vector2(f, 1.0))
		cols.push_back(Color(0.5, 1.0, 0.0))
	for k in range(rays):
		var a := start + k * 2
		tris.append_array(PackedInt32Array([a, a + 1, a + 3]))
		tris.append_array(PackedInt32Array([a, a + 3, a + 2]))

static func _pectoral_fins(verts: PackedVector3Array, uvs: PackedVector2Array,
		cols: PackedColorArray, tris: PackedInt32Array,
		L: float, H: float, W: float) -> void:
	for side in [-1.0, 1.0]:
		var start := verts.size()
		var rays := 6
		var root := Vector3(side * W * 0.85, -H * 0.15, _z(0.16, L))
		for k in range(rays + 1):
			var f := float(k) / float(rays)
			# Fan spreads out, down and slightly back.
			var dir := Vector3(side * (0.9 - 0.5 * f), -0.35 - 0.4 * f, 0.25 + 0.35 * f).normalized()
			var reach: float = L * 0.14 * (1.0 - 0.4 * abs(f * 2.0 - 1.0))
			var tip: Vector3 = root + dir * reach
			verts.push_back(root)
			uvs.push_back(Vector2(f, 0.0))
			cols.push_back(Color(0.5, 1.0, 0.0))
			verts.push_back(tip)
			uvs.push_back(Vector2(f, 1.0))
			cols.push_back(Color(0.5, 1.0, 0.0))
		for k in range(rays):
			var a := start + k * 2
			tris.append_array(PackedInt32Array([a, a + 1, a + 3]))
			tris.append_array(PackedInt32Array([a, a + 3, a + 2]))

static func _compute_normals(verts: PackedVector3Array, tris: PackedInt32Array) -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	var accum := PackedVector3Array()
	accum.resize(verts.size())
	for i in range(verts.size()):
		accum[i] = Vector3.ZERO
	for i in range(0, tris.size(), 3):
		var a: Vector3 = verts[tris[i]]
		var b: Vector3 = verts[tris[i + 1]]
		var c: Vector3 = verts[tris[i + 2]]
		var n := (b - a).cross(c - a)
		accum[tris[i]] += n
		accum[tris[i + 1]] += n
		accum[tris[i + 2]] += n
	for i in range(verts.size()):
		normals[i] = accum[i].normalized() if accum[i].length() > 0.0 else Vector3.UP
	return normals