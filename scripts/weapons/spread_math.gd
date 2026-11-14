class_name SpreadMath
extends RefCounted
## Deterministic shot spread. Pure functions only: a server given the same
## (peer_id, shot_index) reproduces exactly the same direction.

const MASK_32: int = 0xFFFFFFFF


## Spread cone half-angle (degrees) from simulation state.
static func spread_for(definition: WeaponDefinition, is_aiming: bool, is_moving: bool) -> float:
	var spread: float = definition.aim_spread_degrees if is_aiming else definition.base_spread_degrees
	if is_moving:
		spread += definition.moving_spread_bonus_degrees
	return spread


static func make_seed(peer_id: int, shot_index: int) -> int:
	return hash_32(((peer_id & MASK_32) * 73856093) ^ ((shot_index & MASK_32) * 19349663))


## 32-bit integer hash (avalanche finaliser). Same result on every platform.
static func hash_32(value: int) -> int:
	var x: int = value & MASK_32
	x = (((x >> 16) ^ x) * 0x45d9f3b) & MASK_32
	x = (((x >> 16) ^ x) * 0x45d9f3b) & MASK_32
	return ((x >> 16) ^ x) & MASK_32


## Rotates a unit direction to a deterministic point inside the cone of
## spread_degrees half-angle, uniformly distributed over the cone's disc.
static func apply_spread(direction: Vector3, spread_degrees: float, spread_seed: int) -> Vector3:
	if spread_degrees <= 0.0:
		return direction
	var u1: float = float(hash_32(spread_seed)) / float(MASK_32)
	var u2: float = float(hash_32(spread_seed + 1)) / float(MASK_32)
	var angle: float = deg_to_rad(spread_degrees) * sqrt(u1)
	var around: float = TAU * u2
	var helper: Vector3 = Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT
	var right: Vector3 = direction.cross(helper).normalized()
	var up: Vector3 = right.cross(direction).normalized()
	var offset: Vector3 = right * cos(around) + up * sin(around)
	return (direction * cos(angle) + offset * sin(angle)).normalized()
