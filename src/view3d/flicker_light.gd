class_name FlickerLight
extends OmniLight3D
## Lamp light that breathes and flickers like a wick.

var base_energy := 1.0
var _t := randf() * 100.0


func _process(delta: float) -> void:
	_t += delta
	var n := sin(_t * 7.3) * 0.06 + sin(_t * 13.1) * 0.04 + sin(_t * 1.7) * 0.08
	light_energy = base_energy * (1.0 + n)
