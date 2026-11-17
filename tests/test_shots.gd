extends "res://tests/test_case.gd"
## Shot resolution in the real level through the full Player pipeline:
## intent -> WeaponController -> ShotRequest -> ShotResolver -> hit dispatch.

const ScriptedIntentSource = preload("res://tests/scripted_intent_source.gd")
const RIFLE_DAMAGE: float = 25.0

var _tree: SceneTree
var _main: GameManager
var _player: Player
var _next: PlayerIntent
var _last: ShotResult
var _fired: int = 0


func run(tree: SceneTree) -> void:
	_tree = tree
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	(_main.get_node("MouseCapture") as MouseCaptureController).capture_on_start = false
	tree.root.add_child(_main)
	await _ticks(1)
	_player = _main.local_player
	var source: IntentSource = ScriptedIntentSource.new()
	_player.add_child(source)
	_player.set_intent_source(source)
	_next = source.get("next")
	_player.shot_resolved.connect(func(result: ShotResult) -> void: _last = result)
	_player.weapon_event.connect(func(event: WeaponEvent) -> void:
		if event.type == WeaponEvent.Type.FIRED:
			_fired += 1)

	await _test_lane()
	await _test_world_cases()
	await _test_invalid_requests()
	await _test_fire_in_states()
	_test_no_health_logic()
	_main.queue_free()
	await _ticks(1)


func _test_lane() -> void:
	var lane: Node3D = _main.level.get_node("ShootingLane")
	var start: Marker3D = lane.get_node("LaneStart") as Marker3D
	await _place(start.global_position, start.rotation.y)
	for target_name: String in ["Target10", "Target25", "Target50", "TargetSmall"]:
		var target: ShootingTarget = lane.get_node(target_name) as ShootingTarget
		var before: int = target.hit_count
		var result: ShotResult = await _shoot_at(target.global_position)
		check(result.accepted and result.is_hit and result.collider == target,
				"aimed shot hits %s (%.0f m)" % [target_name, start.global_position.distance_to(target.global_position)])
		check(target.hit_count == before + 1, "%s hit_count incremented by the dispatch" % target_name)
		check_near(result.damage, RIFLE_DAMAGE, 0.001, "damage carried in ShotResult (%s)" % target_name)

	var cover: ShootingTarget = lane.get_node("TargetCover") as ShootingTarget
	var low_wall: Node = lane.get_node("LowWall")
	var top: ShotResult = await _shoot_at(cover.global_position + Vector3(0, 0.5, 0))
	check(top.collider == cover, "upper part of the cover target is hittable over the low wall")
	var low: ShotResult = await _shoot_at(Vector3(cover.global_position.x, 0.5, cover.global_position.z))
	check(low.collider == low_wall, "lower part is covered: the low wall takes the shot")

	var sky: ShotResult = await _shoot_dir(Vector3(1, 1, 0).normalized())
	check(sky.accepted and not sky.is_hit, "shot at the sky misses")
	check_near(sky.end_position.distance_to(_next.aim_origin), 100.0, 0.01, "miss ends at rifle max range")


func _test_world_cases() -> void:
	# Camera ray clears the thin wall's east end, but the muzzle path crosses it.
	await _place(Vector3(-4.6, 0.02, -2.5), 0.0)
	var blocked: ShotResult = await _shoot_from(Vector3(-3.0, 1.6, 0.5), Vector3(0, 0, -1))
	check(blocked.is_hit and blocked.collider == _main.level.get_node("Walls/ThinWall"),
			"muzzle-blocked shot hits the nearby wall, not the far aim point")
	check(blocked.distance < 2.0, "blocked shot stops at the wall (%.2f m)" % blocked.distance)

	# The crosshair ray passes through the shooter's own body: the shooter is excluded.
	await _place(Vector3(0, 0.02, 5), 0.0)
	var through_self: ShotResult = await _shoot_from(Vector3(0, 1.2, 7), Vector3(0, 0, -1))
	check(through_self.is_hit and through_self.collider != _player, "shooter's own body is excluded")


func _test_invalid_requests() -> void:
	await _ticks(1) # Resumes inside the physics frame: space queries are valid.
	var base: ShotRequest = _request(Vector3(0, 1.6, 8), Vector3(0, 0, -1))
	check(_player.resolve_shot(base).accepted, "control request is accepted")
	var unknown: ShotRequest = _request(base.aim_origin, base.aim_direction)
	unknown.weapon_id = &"bazooka"
	check(_player.resolve_shot(unknown).reject_reason == ShotValidator.UNKNOWN_WEAPON, "unknown weapon rejected")
	var nan_dir: ShotRequest = _request(base.aim_origin, Vector3(NAN, 0, -1))
	check(_player.resolve_shot(nan_dir).reject_reason == ShotValidator.NON_FINITE, "non-finite direction rejected")
	var long_dir: ShotRequest = _request(base.aim_origin, Vector3(0, 0, -2))
	check(_player.resolve_shot(long_dir).reject_reason == ShotValidator.NOT_NORMALISED, "non-normalised direction rejected")
	var far: ShotRequest = _request(base.aim_origin + Vector3(0, 0, 40), Vector3(0, 0, -1))
	var far_result: ShotResult = _player.resolve_shot(far)
	check(far_result.reject_reason == ShotValidator.ORIGIN_TOO_FAR and not far_result.is_hit, "aim origin too far rejected")


func _test_fire_in_states() -> void:
	await _place(Vector3(0, 0.02, 8), 0.0)
	_next.wants_crouch = true
	await _ticks(3)
	check((await _shoot_dir(Vector3(0, 0, -1))).accepted and _player.is_crouched(), "fires while crouched")
	_next.wants_crouch = false
	await _ticks(3)
	_next.wants_jump = true
	await _ticks(4)
	check(not _player.is_on_floor(), "airborne before firing")
	check((await _shoot_dir(Vector3(0, 0, -1), false)).accepted, "fires while airborne (hip)")
	await _ticks(25)
	_next.move = Vector2(0, -1)
	_next.wants_run = true
	await _ticks(10)
	var before: int = _fired
	var running: ShotResult = await _shoot_dir(Vector3(0, 0, -1), false)
	check(running.accepted and _fired == before + 1
			and _player.get_locomotion_state() == LocomotionState.State.RUNNING, "fires while running")
	_next.move = Vector2.ZERO
	_next.wants_run = false
	await _ticks(10)


## Phase 3 rules 11-12 (replaces the Phase 2 "no damage code at all" scan):
## health changes only inside scripts/combat/; damage is applied (apply_shot /
## apply_flat) only from GameManager (the shot dispatch) and the DamageVolume
## fixture. Phase 4 update (was "no networking code yet"): the multiplayer API
## is used only inside scripts/networking/, and no RPCs exist anywhere (binary
## messages only, architecture §13.1).
func _test_no_health_logic() -> void:
	const COMBAT_DIR: String = "res://scripts/combat/"
	var mutation: RegEx = RegEx.create_from_string(
			"apply_damage\\s*\\(|\\bcurrent\\s*[-+]?=[^=]|\\bhealth\\w*\\s*[-+]?=[^=]|\\.alive\\s*=[^=]")
	var application: RegEx = RegEx.create_from_string("\\bapply_(shot|flat)\\s*\\(")
	var networking: RegEx = RegEx.create_from_string(
			"MultiplayerAPI|MultiplayerPeer|SceneMultiplayer|\\bmultiplayer\\.")
	var rpc: RegEx = RegEx.create_from_string("@rpc|\\brpc(_id)?\\s*\\(")
	var rpcs: PackedStringArray = []
	var mutators: PackedStringArray = []
	var appliers: PackedStringArray = []
	var net: PackedStringArray = []
	for path: String in _scripts("res://scripts"):
		var source: String = FileAccess.get_file_as_string(path)
		if not path.begins_with(COMBAT_DIR):
			if mutation.search(source) != null:
				mutators.append(path.get_file())
			if application.search(source) != null and path.get_file() not in ["game_manager.gd", "damage_volume.gd"]:
				appliers.append(path.get_file())
		if networking.search(source) != null and not path.begins_with("res://scripts/networking/"):
			net.append(path.get_file())
		if rpc.search(source) != null:
			rpcs.append(path.get_file())
	check(mutators.is_empty(), "health is changed only inside scripts/combat/ %s" % [mutators])
	check(appliers.is_empty(), "damage applied only from game_manager.gd / damage_volume.gd %s" % [appliers])
	check(net.is_empty(), "multiplayer API used only in scripts/networking/ %s" % [net])
	check(rpcs.is_empty(), "no RPCs anywhere (binary messages only) %s" % [rpcs])


func _scripts(dir_path: String) -> PackedStringArray:
	var paths: PackedStringArray = []
	for sub: String in DirAccess.get_directories_at(dir_path):
		paths.append_array(_scripts(dir_path.path_join(sub)))
	for file: String in DirAccess.get_files_at(dir_path):
		if file.ends_with(".gd"):
			paths.append(dir_path.path_join(file))
	return paths


## Aims from a camera-like origin (behind and right of the eye) at a world point.
func _shoot_at(point: Vector3) -> ShotResult:
	var origin: Vector3 = _camera_origin((point - _eye()).normalized())
	return await _shoot_from(origin, (point - origin).normalized())


func _shoot_dir(direction: Vector3, aiming: bool = true) -> ShotResult:
	return await _shoot_from(_camera_origin(direction), direction, aiming)


func _shoot_from(origin: Vector3, direction: Vector3, aiming: bool = true) -> ShotResult:
	_next.aim_origin = origin
	_next.aim_direction = direction
	_next.wants_aim = aiming
	_next.look_yaw = MovementMath.yaw_for_direction(Vector3(direction.x, 0, direction.z)) \
			if absf(direction.x) + absf(direction.z) > 0.001 else _player.rotation.y
	await _ticks(8 if aiming else 1) # Let the body turn to the camera yaw while aiming.
	_last = null
	_next.wants_fire = true
	await _ticks(1)
	_next.wants_fire = false
	await _ticks(3)
	_next.wants_aim = false
	if _last == null:
		check(false, "expected a shot to resolve")
		return ShotResult.new()
	return _last


func _request(origin: Vector3, direction: Vector3) -> ShotRequest:
	var request: ShotRequest = ShotRequest.new()
	request.shooter_peer_id = _player.peer_id
	request.weapon_id = &"rifle"
	request.aim_origin = origin
	request.aim_direction = direction
	return request


func _eye() -> Vector3:
	return _player.global_position + Vector3.UP * 1.6


func _camera_origin(direction: Vector3) -> Vector3:
	var right: Vector3 = direction.cross(Vector3.UP).normalized() if absf(direction.y) < 0.99 else Vector3.RIGHT
	return _eye() - direction * 3.5 + right * 0.6


func _place(position: Vector3, yaw: float) -> void:
	_next.move = Vector2.ZERO
	_next.look_yaw = yaw
	_player.velocity = Vector3.ZERO
	_player.global_position = position
	_player.rotation.y = yaw
	_player.reset_physics_interpolation()
	await _ticks(5)


func _ticks(count: int) -> void:
	for _i: int in count:
		await _tree.physics_frame
