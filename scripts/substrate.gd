extends Node3D
## Flat planted-soil bed. The carpet and Iwagumi stones are authored in the
## aquarium GLB; this mesh supplies a continuous dark substrate and floor hit.

var _floor_y := 0.0
var _hx := 0.0
var _z_back := 0.0
var _z_front := 0.0
var _bow := false
var _sag := 0.0
var _material: Material
var _show_surface := true

func configure(floor_y: float, hx: float, z_back: float, z_front: float, bow: bool, sag: float, material: Material = null, show_surface: bool = true, edge_margin: float = 0.00015) -> void:
	_floor_y = floor_y
	_hx = hx - edge_margin
	_z_back = z_back + edge_margin
	_z_front = z_front - edge_margin
	_bow = bow
	_sag = sag
	_material = material
	_show_surface = show_surface

func _ready() -> void:
	name = "PlantedSubstrate"
	var bed := MeshInstance3D.new()
	bed.name = "PlantedSoilSurface"
	bed.mesh = _make_plan_mesh()
	bed.position = Vector3(0, _floor_y + 0.001, (_z_back + _z_front) * 0.5 if not _bow else 0.0)
	bed.material_override = _material
	bed.visible = _show_surface
	add_child(bed)
	var body := StaticBody3D.new()
	body.name = "AquariumFloorCollision"
	var collider := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(bed.mesh.get_faces())
	collider.shape = shape
	body.add_child(collider)
	body.position = bed.position
	add_child(body)

func _make_plan_mesh() -> Mesh:
	if _bow and _sag > 0.0:
		return get_parent().call("_make_bow_plan_mesh", _hx, _z_back, _z_front, _sag, 96, 48, 2.0 * _hx, _front_limit(0.0) - _z_back) as Mesh
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0 * _hx, _z_front - _z_back)
	plane.subdivide_width = 128
	plane.subdivide_depth = 64
	return plane

func _front_limit(x: float) -> float:
	if not _bow or _sag <= 0.0:
		return _z_front
	var radius := (_hx * _hx + _sag * _sag) / (2.0 * _sag)
	var center_z := _z_front + _sag - radius
	return center_z + sqrt(maxf(radius * radius - x * x, 0.0))

func disturb(_world_pos: Vector3, _velocity: Vector3, _radius: float = 0.025, _strength: float = 0.5) -> void:
	# Carpet substrate is fixed in place; fish and bubbles still call this shared
	# contact hook without spawning obsolete sand clouds or displacing the bed.
	pass

func step(_time: float, _delta: float) -> void:
	pass
