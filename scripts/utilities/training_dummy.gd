class_name TrainingDummy
extends StaticBody3D
## TEST FIXTURE, not a player: a capsule that takes damage through the same
## DamageSystem pipeline a remote player will. Flashes when hit; when eliminated
## it hides and stops being hittable until GameManager's RespawnController calls
## respawn(). Entity ids come from a reserved negative range.

const GROUP: StringName = &"training_dummies"
## Presentation only: how long the hit flash shows.
const FLASH_TIME: float = 0.2

@export var health_config: HealthConfig
@export var flash_material: Material

var _alive_layer: int = 0
var _flash_left: float = 0.0
var _idle_material: Material

@onready var _damageable: Damageable = $Damageable
@onready var _mesh: MeshInstance3D = $Mesh
@onready var _shape: CollisionShape3D = $CollisionShape


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	add_to_group(GROUP)
	_alive_layer = collision_layer
	_idle_material = _mesh.material_override
	var capsule: CapsuleShape3D = _shape.shape as CapsuleShape3D
	_damageable.setup(self, func() -> float: return capsule.height, health_config)
	_damageable.damaged.connect(_on_damaged)
	_damageable.eliminated.connect(_on_eliminated)


func get_damageable() -> Damageable:
	return _damageable


## Back up after the respawn delay: visible, hittable, full health.
func respawn() -> void:
	visible = true
	collision_layer = _alive_layer
	_mesh.material_override = _idle_material
	_damageable.restore()


func _on_damaged(_event: DamageEvent) -> void:
	if flash_material == null:
		return
	_mesh.material_override = flash_material
	_flash_left = FLASH_TIME
	set_process(true)


## Goes down: hidden and not hittable (shots and hazards pass through).
func _on_eliminated(_event: DamageEvent) -> void:
	visible = false
	collision_layer = 0
	set_process(false)


func _process(delta: float) -> void:
	_flash_left -= delta
	if _flash_left <= 0.0:
		_mesh.material_override = _idle_material
		set_process(false)
