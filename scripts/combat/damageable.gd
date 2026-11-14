class_name Damageable
extends Node
## Health component for one damageable entity (a player or a test fixture). The
## only place a HealthState changes. Its owner calls setup() once with the body
## (whose collider maps back here through metadata) and a capsule-height provider,
## so HitZoneMath works for crouching players and fixed-height fixtures alike.
## Damage arrives only through DamageSystem.

signal health_changed(current: float, max_health: float)
signal damaged(event: DamageEvent)
signal eliminated(event: DamageEvent)

## Metadata key on the collider that points back to its Damageable.
const META_KEY: StringName = &"damageable"

## Players use their peer_id; fixtures use reserved negative ids.
@export var entity_id: int = 0
## Shown in the kill feed. Data, not hard-coded in the UI.
@export var display_name: String = ""

var health: HealthState
var _body: Node3D
var _height_provider: Callable


func _ready() -> void:
	set_process(false)
	set_physics_process(false)


func setup(body: CollisionObject3D, height_provider: Callable, config: HealthConfig) -> void:
	_body = body
	_height_provider = height_provider
	health = HealthState.new(config.max_health)
	body.set_meta(META_KEY, self)


## The Damageable a collider belongs to, or null (walls, shooting targets).
static func of(collider: Object) -> Damageable:
	if collider == null or not is_instance_valid(collider) or not collider.has_meta(META_KEY):
		return null
	return collider.get_meta(META_KEY) as Damageable


func is_alive() -> bool:
	return health != null and health.alive


## World height of the entity's feet (body origin).
func feet_y() -> float:
	return _body.global_position.y


## Current capsule height (crouch-aware for players).
func capsule_height() -> float:
	return _height_provider.call()


## Applies damage and reports what happened. Called by DamageSystem only.
func receive(amount: float, attacker_id: int, attacker_name: String, zone: HitZone.Zone,
		weapon_id: StringName, shot_index: int) -> DamageEvent:
	var event: DamageEvent = DamageEvent.new()
	event.victim_id = entity_id
	event.victim_name = display_name
	event.attacker_id = attacker_id
	event.attacker_name = attacker_name
	event.amount_requested = amount
	event.zone = zone
	event.weapon_id = weapon_id
	event.shot_index = shot_index
	event.was_already_dead = not health.alive
	event.amount_applied = health.apply_damage(amount)
	event.health_after = health.current
	event.eliminated = not event.was_already_dead and not health.alive
	if event.amount_applied > 0.0:
		health_changed.emit(health.current, health.max_health)
		damaged.emit(event)
	if event.eliminated:
		eliminated.emit(event)
	return event


## Full health and alive again (respawn). Called by the owner's respawn path.
func restore() -> void:
	health.reset()
	health_changed.emit(health.current, health.max_health)
