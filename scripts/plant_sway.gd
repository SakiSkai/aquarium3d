extends Node3D
## Subtle water-driven sway for aquatic plants: the whole node leans gently
## around its base. Node-level animation only — this engine build kills the
## draw call when vertex() writes POSITION, so no shader displacement here.

var _base := Vector3.ZERO
var _t := 0.0
var _phase := 0.0
var _amp := 0.012

func _ready() -> void:
	_base = rotation
	_phase = randf() * TAU
	_amp = randf_range(0.008, 0.018)

func _process(delta: float) -> void:
	_t += delta
	rotation.x = _base.x + sin(_t * 0.7 + _phase) * _amp
	rotation.z = _base.z + cos(_t * 0.55 + _phase * 1.3) * _amp