class_name ShotValidator
extends RefCounted
## Pure checks on an untrusted ShotRequest. Returns an empty reason when valid.

const UNKNOWN_WEAPON: StringName = &"unknown_weapon"
const NON_FINITE: StringName = &"non_finite"
const NOT_NORMALISED: StringName = &"direction_not_normalised"
const ORIGIN_TOO_FAR: StringName = &"aim_origin_too_far"
## Set by Player.resolve_shot (the shooter, not the request, is invalid).
const SHOOTER_DEAD: StringName = &"shooter_dead"


## definition: the shooter's weapon with request.weapon_id, or null if they have none.
## eye_position: feet + CameraConfig.normal_pivot_height, reconstructed by the authority.
## max_origin_distance: CameraConfig.max_aim_origin_distance().
static func validate(request: ShotRequest, definition: WeaponDefinition,
		eye_position: Vector3, max_origin_distance: float) -> StringName:
	if definition == null or definition.weapon_id != request.weapon_id:
		return UNKNOWN_WEAPON
	if not request.aim_origin.is_finite() or not request.aim_direction.is_finite():
		return NON_FINITE
	if not request.aim_direction.is_normalized():
		return NOT_NORMALISED
	if request.aim_origin.distance_to(eye_position) > max_origin_distance:
		return ORIGIN_TOO_FAR
	return &""
