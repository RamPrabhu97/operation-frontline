class_name ShotResolver
extends RefCounted
## Decides what a shot hit: validate -> spread -> crosshair ray (aim point) ->
## muzzle path check. Must run inside the physics step (space queries).
## See docs/PROJECT_ARCHITECTURE.md section 11.

## Shots hit the environment and players.
const SHOT_COLLISION_MASK: int = 1 | 2
## The muzzle segment runs slightly past the aim point so it reliably touches it.
const AIM_POINT_OVERSHOOT: float = 0.05

var _query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()


func _init(shooter_rid: RID) -> void:
	_query.collision_mask = SHOT_COLLISION_MASK
	_query.exclude = [shooter_rid]


## muzzle_position and body_axis_point come from the shooter's body (never the camera).
func resolve(request: ShotRequest, definition: WeaponDefinition, eye_position: Vector3,
		max_origin_distance: float, body_axis_point: Vector3, muzzle_position: Vector3,
		space: PhysicsDirectSpaceState3D) -> ShotResult:
	if not Engine.is_in_physics_frame():
		push_error("ShotResolver.resolve called outside the physics step.")
	var result: ShotResult = ShotResult.new()
	result.shooter_peer_id = request.shooter_peer_id
	result.weapon_id = request.weapon_id
	result.shot_index = request.shot_index
	result.start_position = muzzle_position
	result.reject_reason = ShotValidator.validate(request, definition, eye_position, max_origin_distance)
	if result.reject_reason != &"":
		return result
	result.accepted = true
	result.damage = definition.damage_per_shot

	var spread: float = SpreadMath.spread_for(definition, request.is_aiming, request.is_moving)
	var direction: Vector3 = SpreadMath.apply_spread(request.aim_direction, spread,
			SpreadMath.make_seed(request.shooter_peer_id, request.shot_index))
	var aim_end: Vector3 = request.aim_origin + direction * definition.max_range
	var aim_hit: Dictionary = _cast(space, request.aim_origin, aim_end, false)
	var aim_point: Vector3 = aim_hit.get("position", aim_end)
	var aim_collider: Object = aim_hit.get("collider", null)

	# Muzzle path: body axis -> muzzle (muzzle through a thin wall), then muzzle -> aim point.
	var blocker: Dictionary = _cast(space, body_axis_point, muzzle_position, true)
	if blocker.is_empty():
		var to_aim: Vector3 = aim_point - muzzle_position
		var overshoot: Vector3 = to_aim.normalized() * AIM_POINT_OVERSHOOT if to_aim.length() > 0.001 else Vector3.ZERO
		blocker = _cast(space, muzzle_position, aim_point + overshoot, true)
	if not blocker.is_empty() and blocker.get("collider") != aim_collider:
		_fill_hit(result, blocker)
	elif not aim_hit.is_empty():
		_fill_hit(result, aim_hit)
	else:
		result.end_position = aim_end
	result.distance = muzzle_position.distance_to(result.end_position)
	return result


func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, from_inside: bool) -> Dictionary:
	_query.from = from
	_query.to = to
	_query.hit_from_inside = from_inside
	return space.intersect_ray(_query)


func _fill_hit(result: ShotResult, hit: Dictionary) -> void:
	result.is_hit = true
	result.end_position = hit["position"]
	result.normal = hit["normal"]
	result.collider = hit["collider"]
