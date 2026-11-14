@tool
class_name ShootingTarget
extends LevelBlock
## Test-level target. Counts resolved hits and flashes briefly. It has no health
## and no damage logic: it only proves which object a shot resolved to.

const FLASH_TIME: float = 0.2

@export var flash_material: Material

var hit_count: int = 0
var _flash_left: float = 0.0


## Called by the hit dispatch (GameManager) for each accepted shot that hit this target.
func on_shot_hit(_result: ShotResult) -> void:
	hit_count += 1
	if Engine.is_editor_hint() or flash_material == null:
		return
	set_surface_material(flash_material)
	_flash_left = FLASH_TIME
	set_process(true)


func _process(delta: float) -> void:
	_flash_left -= delta
	if _flash_left <= 0.0:
		set_surface_material(material)
		set_process(false)
