extends Node3D
## Moves the clouds of the toon look gently and wraps them. Presentation only.
var clouds: Node3D
var drift := 0.9
var span := 160.0
func _process(delta: float) -> void:
	if clouds == null: return
	clouds.position.x += delta * drift
	if clouds.position.x > span * 0.5: clouds.position.x -= span
