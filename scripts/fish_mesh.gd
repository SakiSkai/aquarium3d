class_name FishMeshBuilder
extends RefCounted

# Builds a procedural SKINNED fish mesh (body loft + fins) oriented with the
# nose at -Z (Godot forward convention). Vertex color R = dorsal factor,
# G = fin flag. Bones are emitted in FishRig.BONE_ORDER; body/fins are bound
# to a spine chain so undulation is a real traveling wave (Skeleton3D skinning).

# Bone layout (index order == Skeleton3D.add_bone order):
#  0 root        (head, t=0.08)
#  1 spine0      t=0.28
#  2 spine1      t=0.46
#  3 spine2      t=0.64
#  4 spine3      t=0.80
#  5 caudal0     t=0.93 (caudal peduncle)
#  6 caudal1     t=1.02 (tail base)
#  7 pectL       (pectoral fin root, -X side)
#  8 pectR       (pectoral fin root, +X side)
const BONE_T := [0.08, 0.28, 0.46, 0.64, 0.80, 0.93, 1.02]

# Spine bone centers along the body for weight blending.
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

# Skin weights for a body station at parameter t. Returns [idx0, idx1, w0, w1]
# using the spine chain (bones 0..6). Smooth blend between neighboring bones.
static func _spine_weights(t: float) -> Array:
	var bt: Array = BONE_T
	# Head region fully on root bone.
	if t <= bt[0]:
		return [0, 0, 1.0, 0.0]
	for i in range(1, bt.size()):
		if t <= bt[i]:
			if i == 0:
				return [0, 0, 1.0, 0.0]
			var f: float = (t - float(bt[i - 1])) / (float(bt[i]) - float(bt[i - 1]))
			# Smoothstep the blend for smooth deformation across joints.
			f = f * f * (3.0 - 2.0 * f)
			return [i - 1, i, 1.0 - f, f]
	return [bt.size() - 1, bt.size() - 1, 1.0, 0.0]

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
	var bidx := PackedInt32Array()   # bone indices, 4 per vertex
	var wts := PackedFloat32Array()  # bone weights: 4 floats per vertex

	# ---------- Body ----------
	var body_start := verts.size()
	# Nose cap center vertex.
	_append_vert(verts, uvs, cols, bidx, wts, Vector3(0, 0, -L * 0.5 - L * 0.02), Vector2(0.5, 0.0), Color(0.75, 0.0, 0.0), [0, 0, 1.0, 0.0])
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var ry := H * _v_profile(t)
		var rx := W * _h_profile(t)
		var z := _z(t, L)
		for j in range(ring + 1):
			var theta := TAU * float(j) / float(ring)
			var d := 0.5 + 0.5 * cos(theta) # 1 at top, 0 at bottom
			_append_vert(verts, uvs, cols, bidx, wts, Vector3(rx * sin(theta), ry * cos(theta), z), Vector2(float(j) / float(ring), t), Color(d, 0.0, 0.0), _spine_weights(t))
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
	# Weighted to nearest spine bone so the fin follows the body wave.
	_fin_strip(verts, uvs, cols, tris, bidx, wts, func(t: float) -> Vector3:
		var ry := H * _v_profile(t)
		return Vector3(0, ry * 0.9, _z(t, L)), func(t: float) -> Vector3:
		var ry := H * _v_profile(t)
		var h := H * 0.6 * pow(sin(PI * clamp((t - 0.3) / 0.42, 0.0, 1.0)), 1.1)
		return Vector3(0, ry * 0.9 + h, _z(t, L)), 0.3, 0.72, 8)

	# ---------- Anal fin ----------
	_fin_strip(verts, uvs, cols, tris, bidx, wts, func(t: float) -> Vector3:
		var ry := H * _v_profile(t)
		return Vector3(0, -ry * 0.9, _z(t, L)), func(t: float) -> Vector3:
		var ry := H * _v_profile(t)
		var h := H * 0.3 * pow(sin(PI * clamp((t - 0.58) / 0.3, 0.0, 1.0)), 1.1)
		return Vector3(0, -ry * 0.9 - h, _z(t, L)), 0.58, 0.88, 7)

	# ---------- Caudal fin (vertical fan) ----------
	_caudal_fin(verts, uvs, cols, tris, bidx, wts, L, H)

	# ---------- Pectoral fins ----------
	_pectoral_fins(verts, uvs, cols, tris, bidx, wts, L, H, W)

	# ---------- Eyes ----------
	_eye_verts(verts, uvs, cols, tris, bidx, wts, L, H, W)

	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_NORMAL] = _compute_normals(verts, tris)
	arrays[Mesh.ARRAY_INDEX] = tris
	arrays[Mesh.ARRAY_BONES] = bidx
	arrays[Mesh.ARRAY_WEIGHTS] = wts
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _append_vert(verts: PackedVector3Array, uvs: PackedVector2Array,
		cols: PackedColorArray, bidx: PackedInt32Array, wts: PackedFloat32Array,
		v: Vector3, uv: Vector2, col: Color, w: Array) -> void:
	verts.push_back(v)
	uvs.push_back(uv)
	cols.push_back(col)
	bidx.append_array(PackedInt32Array([w[0], w[1], 0, 0]))
	wts.push_back(w[2]); wts.push_back(w[3]); wts.push_back(0.0); wts.push_back(0.0)

# Two-row membrane strip between base(t) and tip(t) curves.
static func _fin_strip(verts: PackedVector3Array, uvs: PackedVector2Array,
		cols: PackedColorArray, tris: PackedInt32Array,
		bidx: PackedInt32Array, wts: PackedFloat32Array,
		base_fn: Callable, tip_fn: Callable,
		t0: float, t1: float, n: int) -> void:
	var start := verts.size()
	for i in range(n + 1):
		var t := lerpf(t0, t1, float(i) / float(n))
		var b: Vector3 = base_fn.call(t)
		var tp: Vector3 = tip_fn.call(t)
		var w := _spine_weights(t)
		_append_vert(verts, uvs, cols, bidx, wts, b, Vector2(float(i) / float(n), 0.0), Color(0.5, 1.0, 0.0), w)
		_append_vert(verts, uvs, cols, bidx, wts, tp, Vector2(float(i) / float(n), 1.0), Color(0.5, 1.0, 0.0), w)
	for i in range(n):
		var a := start + i * 2
		tris.append_array(PackedInt32Array([a, a + 1, a + 3]))
		tris.append_array(PackedInt32Array([a, a + 3, a + 2]))

static func _caudal_fin(verts: PackedVector3Array, uvs: PackedVector2Array,
		cols: PackedColorArray, tris: PackedInt32Array,
		bidx: PackedInt32Array, wts: PackedFloat32Array,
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
		# Inner row: caudal0 (peduncle). Outer row: caudal1 (tail base).
		_append_vert(verts, uvs, cols, bidx, wts, inner, Vector2(f, 0.0), Color(0.5, 1.0, 0.0), [5, 6, 0.6, 0.4])
		_append_vert(verts, uvs, cols, bidx, wts, outer, Vector2(f, 1.0), Color(0.5, 1.0, 0.0), [6, 6, 1.0, 0.0])
	for k in range(rays):
		var a := start + k * 2
		tris.append_array(PackedInt32Array([a, a + 1, a + 3]))
		tris.append_array(PackedInt32Array([a, a + 3, a + 2]))

static func _pectoral_fins(verts: PackedVector3Array, uvs: PackedVector2Array,
		cols: PackedColorArray, tris: PackedInt32Array,
		bidx: PackedInt32Array, wts: PackedFloat32Array,
		L: float, H: float, W: float) -> void:
	for side in [-1.0, 1.0]:
		var start := verts.size()
		var bone := 7 if side < 0.0 else 8
		var rays := 6
		var root := Vector3(side * W * 0.85, -H * 0.15, _z(0.16, L))
		for k in range(rays + 1):
			var f := float(k) / float(rays)
			# Fan spreads out, down and slightly back.
			var dir := Vector3(side * (0.9 - 0.5 * f), -0.35 - 0.4 * f, 0.25 + 0.35 * f).normalized()
			var reach: float = L * 0.14 * (1.0 - 0.4 * abs(f * 2.0 - 1.0))
			var tip: Vector3 = root + dir * reach
			# Root row blends pectoral bone -> head bone; tip row pectoral only.
			var wr: Array = [bone, 0, 0.7, 0.3] if f < 0.25 else [bone, bone, 1.0, 0.0]
			_append_vert(verts, uvs, cols, bidx, wts, root, Vector2(f, 0.0), Color(0.5, 1.0, 0.0), wr)
			_append_vert(verts, uvs, cols, bidx, wts, tip, Vector2(f, 1.0), Color(0.5, 1.0, 0.0), [bone, bone, 1.0, 0.0])
		for k in range(rays):
			var a := start + k * 2
			tris.append_array(PackedInt32Array([a, a + 1, a + 3]))
			tris.append_array(PackedInt32Array([a, a + 3, a + 2]))

# Simple eyeball spheres bound to the head bone so eyes track the head.
static func _eye_verts(verts: PackedVector3Array, uvs: PackedVector2Array,
		cols: PackedColorArray, tris: PackedInt32Array, bidx: PackedInt32Array, wts: PackedFloat32Array,
		L: float, H: float, W: float) -> void:
	var er := minf(H * 0.16, W * 0.5)
	for side in [-1.0, 1.0]:
		var start := verts.size()
		var center := Vector3(side * W * 0.55, H * 0.18, -L * 0.38)
		var segs := 8
		var rings := 6
		for i in range(rings + 1):
			var phi := PI * float(i) / float(rings)
			for j in range(segs):
				var theta := TAU * float(j) / float(segs)
				var d := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
				_append_vert(verts, uvs, cols, bidx, wts, center + d * er,
					Vector2(float(j) / float(segs), float(i) / float(rings)),
					Color(0.5, 2.0, 0.0), [0, 0, 1.0, 0.0])
		for i in range(rings):
			for j in range(segs):
				var a := start + i * segs + j
				var b := start + i * segs + (j + 1) % segs
				var c := start + (i + 1) * segs + (j + 1) % segs
				var dd := start + (i + 1) * segs + j
				tris.append_array(PackedInt32Array([a, b, c]))
				tris.append_array(PackedInt32Array([a, c, dd]))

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