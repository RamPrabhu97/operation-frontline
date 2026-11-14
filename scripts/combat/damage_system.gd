class_name DamageSystem
extends RefCounted
## The single damage authority. Shots arrive from GameManager._dispatch_hit()
## (apply_shot), hazards from the DamageVolume fixture (apply_flat). Every
## applied event is re-emitted here so HUD, hit markers and the kill feed listen
## in one place. A future server calls the same functions for validated hits.

signal damage_applied(event: DamageEvent)
signal entity_eliminated(event: DamageEvent)

## Attacker id/name for environmental damage (hazards).
const ENVIRONMENT_ID: int = -1
const ENVIRONMENT_NAME: String = "Environment"

var _config: HealthConfig
## entity_id -> Damageable, for attacker display names.
var _registry: Dictionary = {}


func _init(config: HealthConfig) -> void:
	_config = config


func register(damageable: Damageable) -> void:
	_registry[damageable.entity_id] = damageable


func unregister(damageable: Damageable) -> void:
	_registry.erase(damageable.entity_id)


func name_of(entity_id: int) -> String:
	if entity_id == ENVIRONMENT_ID:
		return ENVIRONMENT_NAME
	var known: Damageable = _registry.get(entity_id) as Damageable
	return known.display_name if known != null else "Player %d" % entity_id


## Applies a resolved shot. Returns null when nothing damageable was hit
## (rejected shot, miss, wall, shooting target).
func apply_shot(result: ShotResult) -> DamageEvent:
	if not result.accepted or not result.is_hit:
		return null
	var victim: Damageable = Damageable.of(result.collider)
	if victim == null:
		return null
	var zone: HitZone.Zone = HitZoneMath.classify(result.end_position.y, victim.feet_y(),
			victim.capsule_height(), _config)
	var amount: float = result.damage * HitZoneMath.multiplier(zone, _config)
	return _publish(victim.receive(amount, result.shooter_peer_id, name_of(result.shooter_peer_id),
			zone, result.weapon_id, result.shot_index))


## Zone-less damage (hazards): no weapon, no shot index.
func apply_flat(victim: Damageable, amount: float, attacker_id: int, attacker_name: String) -> DamageEvent:
	return _publish(victim.receive(amount, attacker_id, attacker_name, HitZone.Zone.NONE, &"", -1))


func _publish(event: DamageEvent) -> DamageEvent:
	if event.amount_applied > 0.0:
		damage_applied.emit(event)
	if event.eliminated:
		entity_eliminated.emit(event)
	return event
