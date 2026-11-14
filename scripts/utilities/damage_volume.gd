class_name DamageVolume
extends Area3D
## TEST FIXTURE (hazard): every hazard_interval of simulation time it applies
## hazard_damage to each Damageable body inside, through DamageSystem.apply_flat,
## as the "Environment" attacker. Per-body accumulators, no Timer nodes. Physics
## processing runs only while something is inside. GameManager injects the
## DamageSystem when the level loads.

const GROUP: StringName = &"damage_volumes"
## Float tolerance so an interval that lands on a tick boundary fires on that tick.
const EPSILON: float = 0.0001

@export var health_config: HealthConfig

## Set by GameManager; the volume does nothing without it.
var damage_system: DamageSystem
## Damageable -> simulation seconds accumulated since its last damage.
var _inside: Dictionary = {}


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	add_to_group(GROUP)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _physics_process(delta: float) -> void:
	if damage_system == null or health_config == null:
		return
	for victim: Damageable in _inside.keys():
		var elapsed: float = _inside[victim] + delta
		if elapsed >= health_config.hazard_interval - EPSILON:
			elapsed -= health_config.hazard_interval
			damage_system.apply_flat(victim, health_config.hazard_damage,
					DamageSystem.ENVIRONMENT_ID, DamageSystem.ENVIRONMENT_NAME)
		_inside[victim] = elapsed


func _on_body_entered(body: Node3D) -> void:
	var victim: Damageable = Damageable.of(body)
	if victim != null and victim.is_alive():
		_inside[victim] = 0.0
		set_physics_process(true)


func _on_body_exited(body: Node3D) -> void:
	var victim: Damageable = Damageable.of(body)
	if victim != null:
		_inside.erase(victim)
	if _inside.is_empty():
		set_physics_process(false)
