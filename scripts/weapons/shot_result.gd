class_name ShotResult
extends RefCounted
## Outcome of one resolved (or rejected) shot. Decided by ShotResolver only.

## Method a hit object may implement to be told about a resolved hit.
const HIT_CALLBACK: StringName = &"on_shot_hit"

var accepted: bool = false
## Empty when accepted; otherwise one of the ShotValidator reasons.
var reject_reason: StringName = &""
var shooter_peer_id: int = 0
var weapon_id: StringName = &""
var shot_index: int = 0
var is_hit: bool = false
## Muzzle position (tracer start).
var start_position: Vector3 = Vector3.ZERO
## Hit point, or the end of the range on a miss.
var end_position: Vector3 = Vector3.ZERO
## Surface normal at the hit (zero when the muzzle started inside a collider).
var normal: Vector3 = Vector3.ZERO
var collider: Object = null
## Distance from the muzzle to end_position.
var distance: float = 0.0
## Carried from WeaponDefinition.damage_per_shot; DamageSystem applies it x zone multiplier.
var damage: float = 0.0


## A rejected result for a request (accepted stays false).
static func rejected(request: ShotRequest, reason: StringName) -> ShotResult:
	var result: ShotResult = ShotResult.new()
	result.shooter_peer_id = request.shooter_peer_id
	result.weapon_id = request.weapon_id
	result.shot_index = request.shot_index
	result.reject_reason = reason
	return result
