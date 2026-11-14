extends "res://tests/scene_test_case.gd"
## Phase 3B: the damage pipeline in the real level, headless. Real shots from the
## player at the training-dummy FIXTURES (zones, weapon damage, elimination once,
## cover), no damage to walls/targets or to the shooter, the DamageVolume FIXTURE
## eliminating the player once, and the dead-player rules (rule 8).

const Z = HitZone.Zone

var _lane: Node3D
var _cfg: HealthConfig


func run(tree: SceneTree) -> void:
	await start(tree)
	_lane = main.level.get_node("ShootingLane")
	_cfg = main.health_config
	await _test_zones_rifle()
	await _test_four_shots_eliminate()
	await _test_pistol_and_cover()
	await _test_no_victim()
	await _test_no_self_damage()
	_test_crouched_player_zone()
	await _test_volume_eliminates_player()
	await _test_dead_player_rules()
	await finish()


func _dummy(node_name: String) -> TrainingDummy:
	return _lane.get_node(node_name) as TrainingDummy


func _test_zones_rifle() -> void:
	var start: Marker3D = _lane.get_node("LaneStart") as Marker3D
	await place(start.global_position, start.rotation.y)
	var dummy: TrainingDummy = _dummy("Dummy11")
	var d: Damageable = dummy.get_damageable()
	check(d.entity_id == -101 and d.display_name == "Dummy 1" and d.is_alive(), "Dummy 1 fixture ready (id -101)")
	# [height on the 1.8 m capsule, expected zone, expected damage]
	var cases: Array = [[1.0, Z.BODY, 25.0], [1.62, Z.HEAD, 50.0], [0.3, Z.LEGS, 18.75]]
	var expected_health: float = 100.0
	for c: Array in cases:
		var mark: int = damage_events.size()
		await shoot_at(dummy.global_position + Vector3(0, c[0], 0))
		var got: Array[DamageEvent] = events_for(d.entity_id, mark)
		expected_health -= c[2]
		check(got.size() == 1 and got[0].zone == c[1] and is_equal_approx(got[0].amount_applied, c[2])
				and is_equal_approx(d.health.current, expected_health) and got[0].attacker_id == player.peer_id
				and got[0].weapon_id == &"rifle",
				"rifle %s hit on Dummy 1: %.2f damage, health %.2f" % [HitZone.display_name(c[1]), c[2], expected_health])


func _test_four_shots_eliminate() -> void:
	var dummy: TrainingDummy = _dummy("Dummy25")
	var d: Damageable = dummy.get_damageable()
	var mark: int = eliminations.size()
	for i: int in 4:
		await shoot_at(dummy.global_position + Vector3(0, 1.0, 0))
	var downs: Array[DamageEvent] = eliminations.slice(mark)
	check(not d.is_alive() and d.health.current == 0.0, "four rifle body shots take Dummy 2 to 0")
	check(downs.size() == 1 and downs[0].victim_name == "Dummy 2" and downs[0].attacker_name == "Player 1"
			and downs[0].weapon_id == &"rifle" and downs[0].zone == Z.BODY,
			"exactly one elimination event, with attacker, weapon and zone")
	check(not dummy.visible and dummy.collision_layer == 0, "eliminated dummy is hidden and not hittable")
	var fifth: ShotResult = await shoot_at(dummy.global_position + Vector3(0, 1.0, 0))
	check(fifth.collider != dummy and eliminations.size() == mark + 1, "a fifth shot passes through: no second elimination")


func _test_pistol_and_cover() -> void:
	var dummy: TrainingDummy = _dummy("DummyCover")
	var d: Damageable = dummy.get_damageable()
	await place(Vector3(0, 0.02, 14.3), -PI / 2.0)
	next.requested_weapon_slot = 1
	await ticks(15)
	var mark: int = damage_events.size()
	var over: ShotResult = await shoot_at(dummy.global_position + Vector3(0, 1.25, 0))
	var got: Array[DamageEvent] = events_for(d.entity_id, mark)
	check(over.collider == dummy and got.size() == 1 and got[0].weapon_id == &"pistol"
			and is_equal_approx(got[0].amount_applied, 35.0), "pistol body shot over the low wall: 35 damage")
	var low: ShotResult = await shoot_at(dummy.global_position + Vector3(0, 0.4, 0))
	check(low.collider == _lane.get_node("LowWall") and events_for(d.entity_id, mark).size() == 1,
			"low shot hits the cover wall: no damage")
	next.requested_weapon_slot = 0
	await ticks(16)


func _test_no_victim() -> void:
	var start: Marker3D = _lane.get_node("LaneStart") as Marker3D
	await place(start.global_position, start.rotation.y)
	var mark: int = damage_events.size()
	var target: Node3D = _lane.get_node("Target10")
	var on_target: ShotResult = await shoot_at(target.global_position)
	check(on_target.collider == target and main.damage_system.apply_shot(on_target) == null,
			"shooting target: hit counted, no victim")
	var on_wall: ShotResult = await shoot_at(Vector3(-30, 1.5, 20))
	check(on_wall.is_hit and Damageable.of(on_wall.collider) == null, "perimeter wall: no victim")
	check(damage_events.size() == mark, "no damage from target or wall hits")


func _test_no_self_damage() -> void:
	await place(Vector3(0, 0.02, 0), 0.0)
	var mark: int = damage_events.size()
	# Camera-like origin behind the player, aimed straight through the player's own chest.
	var chest: Vector3 = player.global_position + Vector3(0, 1.2, 0)
	var origin: Vector3 = chest + Vector3(0.0, 0.5, 3.0)
	var shot: ShotResult = await shoot_from(origin, (chest - origin).normalized(), false)
	check(shot.accepted and shot.collider != player and events_for(player.peer_id, mark).is_empty()
			and player.get_damageable().health.current == 100.0, "the shooter cannot hit or damage themselves")


## The player's zones use its current (crouched) capsule height via the provider.
func _test_crouched_player_zone() -> void:
	var d: Damageable = player.get_damageable()
	var move: PlayerMovementConfig = player.movement_config
	check(is_equal_approx(d.capsule_height(), move.standing_height), "player provider: standing capsule height")
	var y: float = d.feet_y() + 1.0
	check(HitZoneMath.classify(y, d.feet_y(), move.standing_height, _cfg) == Z.BODY
			and HitZoneMath.classify(y, d.feet_y(), move.crouch_height, _cfg) == Z.HEAD,
			"1.0 m up the player: body standing, head crouched")


func _test_volume_eliminates_player() -> void:
	var volume: DamageVolume = main.level.get_node("DamageVolume") as DamageVolume
	check(volume.damage_system == main.damage_system, "damage volume has the session DamageSystem")
	var mark: int = damage_events.size()
	var elim_mark: int = eliminations.size()
	await place(volume.global_position + Vector3(0, 0.02, 0), 0.0)
	await ticks(90) # 3 s: 5 hits of 20 every 0.5 s = 100
	var hits: Array[DamageEvent] = events_for(player.peer_id, mark)
	check(hits.size() == 5 and hits[0].attacker_id == DamageSystem.ENVIRONMENT_ID
			and hits[0].attacker_name == "Environment" and hits[0].zone == Z.NONE and hits[0].weapon_id == &""
			and is_equal_approx(hits[0].amount_applied, 20.0), "volume: 5 hits of 20 as Environment, no zone/weapon (got %d)" % hits.size())
	var downs: Array[DamageEvent] = eliminations.slice(elim_mark)
	check(not player.is_alive() and downs.size() == 1 and downs[0].victim_id == player.peer_id,
			"volume eliminates the player exactly once")
	check(player.collision_layer == 0, "dead player's body is not on any collision layer")


func _test_dead_player_rules() -> void:
	var inv: WeaponInventory = player.get_weapon_inventory()
	var before_pos: Vector3 = player.global_position
	var mag: int = inv.ammo_in_magazine[0]
	var shots_before: int = fired
	next.move = Vector2(0, -1)
	next.wants_run = true
	next.wants_fire = true
	next.wants_aim = true
	next.wants_jump = true
	next.wants_reload = true
	next.requested_weapon_slot = 1
	await ticks(30)
	var moved: float = Vector2(player.global_position.x - before_pos.x, player.global_position.z - before_pos.z).length()
	check(moved < 0.001 and is_zero_approx(player.velocity.x) and is_zero_approx(player.velocity.z),
			"dead: no movement (moved %.4f m)" % moved)
	check(fired == shots_before and inv.ammo_in_magazine[0] == mag and inv.current_slot == 0
			and inv.state == WeaponInventory.State.READY, "dead: no fire, reload or switch")
	check(player.is_on_floor() and player.get_locomotion_state() == LocomotionState.State.IDLE
			and not player.is_aiming(), "dead: grounded, IDLE, not aiming")
	next.move = Vector2.ZERO
	next.wants_run = false
	next.wants_fire = false
	next.wants_aim = false

	var request: ShotRequest = ShotRequest.new()
	request.shooter_peer_id = player.peer_id
	request.weapon_id = &"rifle"
	request.aim_origin = eye()
	request.aim_direction = Vector3.FORWARD
	check(player.resolve_shot(request).reject_reason == ShotValidator.SHOOTER_DEAD, "a dead shooter's request is rejected")

	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			player.global_position + Vector3(0, 1.0, -3.0), player.global_position + Vector3(0, 1.0, 3.0),
			ShotResolver.SHOT_COLLISION_MASK)
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
	check(hit.get("collider") != player, "a shot ray passes through the dead body")

	var forced: ShotResult = ShotResult.new()
	forced.accepted = true
	forced.is_hit = true
	forced.collider = player
	forced.damage = 25.0
	forced.end_position = player.global_position + Vector3(0, 1.0, 0)
	var elim_count: int = eliminations.size()
	var event: DamageEvent = main.damage_system.apply_shot(forced)
	check(event.was_already_dead and event.amount_applied == 0.0 and event.amount_requested == 25.0
			and eliminations.size() == elim_count and player.get_damageable().health.current == 0.0,
			"damage to the dead: ignored, flagged was_already_dead, no second elimination")
