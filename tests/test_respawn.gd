extends "res://tests/scene_test_case.gd"
## Phase 3C: elimination, respawn and feedback in the real level. Rule 9 (every
## reset item, timing exact to the tick), HUD pieces matching the authoritative
## state (driven by explicit advance() steps), dummy respawn, and no object
## growth over 20 eliminate-respawn cycles.

const FLASH_STEP: float = 1.0 / 30.0

var _hud: Node
var _elim_frame: int = -1
var _snapshot: Dictionary = {}


func run(tree: SceneTree) -> void:
	await start(tree)
	_hud = main.get_node("HUD")
	_hud.process_mode = Node.PROCESS_MODE_DISABLED # HUD time advances only via advance()
	await _test_player_respawn()
	await _test_hit_marker_and_dummy_respawn()
	await finish()
	await _test_cycles_flat()


func _test_player_respawn() -> void:
	var d: Damageable = player.get_damageable()
	var inv: WeaponInventory = player.get_weapon_inventory()
	var health_hud: HealthHud = _hud.get_node("HealthHud")
	var flash: DamageFlash = _hud.get_node("DamageFlash")
	var message: CombatMessage = _hud.get_node("CombatMessage")
	var ammo: AmmoHud = _hud.get_node("AmmoHud")
	check(health_hud.visible and health_hud.get_text() == "100 / 100" and is_equal_approx(health_hud.get_fill_ratio(), 1.0),
			"HUD health starts at 100 / 100, full bar")
	d.eliminated.connect(func(_e: DamageEvent) -> void: _elim_frame = Engine.get_physics_frames())
	player.respawned.connect(_take_snapshot)

	# Spend ammo on both weapons, end on the pistol.
	await place(Vector3(0, 0.02, 0), 0.0)
	next.wants_fire = true
	await ticks(13) # rifle: 5 shots
	next.wants_fire = false
	next.requested_weapon_slot = 1
	await ticks(14)
	for i: int in 2:
		next.wants_fire = true
		await ticks(1)
		next.wants_fire = false
		await ticks(7)
	check(inv.current_slot == 1 and inv.ammo_in_magazine[0] == 25 and inv.ammo_in_magazine[1] == 10,
			"before death: rifle 25, pistol 10, pistol equipped")

	# Walk into the hazard crouched and aiming; keep both held through death and respawn.
	var volume: Node3D = main.level.get_node("DamageVolume")
	next.wants_crouch = true
	next.wants_aim = true
	await place(volume.global_position + Vector3(0, 0.02, 0), 0.0)
	await ticks(12) # first hit lands 15 ticks after entering
	check(health_hud.get_text() == "80 / 100" and is_equal_approx(health_hud.get_fill_ratio(), 0.8),
			"HUD shows 80 / 100 and a 0.8 bar after the first hazard hit")
	check(flash.visible and flash.color.a > 0.0, "damage flash shown on damage")
	for i: int in 10:
		flash.advance(FLASH_STEP)
	check(not flash.visible, "damage flash gone after 0.3 s of advance()")
	await ticks(70)
	check(not player.is_alive() and player.is_crouched(), "eliminated by the hazard while crouched")
	check(health_hud.get_text() == "0 / 100" and is_zero_approx(health_hud.get_fill_ratio()), "HUD shows 0 / 100 at elimination")
	check(message.visible and message.text == "ELIMINATED\nRespawn in 3", "ELIMINATED with a 3 s countdown (got %s)" % message.text.c_escape())
	await ticks(31)
	message.advance(0.0)
	check(message.text == "ELIMINATED\nRespawn in 2", "countdown follows the respawn timer (got %s)" % message.text.c_escape())
	next.wants_reload = true # pressed while dead: must not leak into the new life
	await ticks(62)
	check(not _snapshot.is_empty(), "player respawned")
	if _snapshot.is_empty():
		return
	var spawn: Transform3D = main.select_spawn_point(player)
	check(_snapshot.frame - _elim_frame == 90, "respawn exactly 90 ticks (3.0 s) after elimination (got %d)" % (_snapshot.frame - _elim_frame))
	check(_snapshot.position.is_equal_approx(spawn.origin) and is_equal_approx(_snapshot.yaw, spawn.basis.get_euler().y),
			"respawned at the spawn marker, facing its direction")
	check(_snapshot.alive and _snapshot.health == 100.0, "alive with full health")
	check(_snapshot.ammo == [30, 90, 12, 48] and _snapshot.slot == 0 and _snapshot.weapon_state == WeaponInventory.State.READY,
			"starting ammo on both weapons, rifle equipped, READY (got %s)" % [_snapshot.ammo])
	check(_snapshot.locomotion == LocomotionState.State.IDLE and not _snapshot.aiming and _snapshot.velocity == Vector3.ZERO,
			"IDLE, not aiming, no leftover velocity")
	check(is_equal_approx(_snapshot.height, player.movement_config.standing_height) and not _snapshot.crouched,
			"standing capsule although crouched at death")
	check(_snapshot.layer == 2, "hittable again (collision layer restored)")
	check(_snapshot.hud_health == "100 / 100" and _snapshot.hud_ammo == "30 / 90" and not _snapshot.message_visible,
			"HUD after respawn: 100 / 100, 30 / 90, message hidden")
	check(inv.state != WeaponInventory.State.RELOADING, "reload pressed while dead did not start a reload")
	next.wants_crouch = false
	next.wants_aim = false
	next.wants_reload = false
	await ticks(3)


func _take_snapshot() -> void:
	var inv: WeaponInventory = player.get_weapon_inventory()
	_snapshot = {
		frame = Engine.get_physics_frames(),
		position = player.global_position,
		yaw = player.rotation.y,
		alive = player.is_alive(),
		health = player.get_damageable().health.current,
		ammo = [inv.ammo_in_magazine[0], inv.ammo_reserve[0], inv.ammo_in_magazine[1], inv.ammo_reserve[1]],
		slot = inv.current_slot,
		weapon_state = inv.state,
		locomotion = player.get_locomotion_state(),
		aiming = player.is_aiming(),
		velocity = player.velocity,
		height = player.get_collision_height(),
		crouched = player.is_crouched(),
		layer = player.collision_layer,
		hud_health = (_hud.get_node("HealthHud") as HealthHud).get_text(),
		hud_ammo = (_hud.get_node("AmmoHud") as AmmoHud).get_ammo_text(),
		message_visible = (_hud.get_node("CombatMessage") as CombatMessage).visible,
	}


func _test_hit_marker_and_dummy_respawn() -> void:
	var marker: HitMarker = _hud.get_node("HitMarker")
	var message: CombatMessage = _hud.get_node("CombatMessage")
	var cfg: CombatHudConfig = (_hud as Hud).config
	var lane: Node3D = main.level.get_node("ShootingLane")
	var start_marker: Marker3D = lane.get_node("LaneStart")
	await place(start_marker.global_position, start_marker.rotation.y)
	var d1: TrainingDummy = lane.get_node("Dummy11")
	await shoot_at(d1.global_position + Vector3(0, 1.0, 0))
	check(marker.visible and marker.get_color() == cfg.hit_color, "hit marker on a body hit (hit colour)")
	for i: int in 5:
		marker.advance(FLASH_STEP)
	check(not marker.visible, "hit marker gone after 0.15 s of advance()")
	await shoot_at(d1.global_position + Vector3(0, 1.62, 0))
	check(marker.visible and marker.get_color() == cfg.head_hit_color, "head-hit colour on a headshot")

	var d2: TrainingDummy = lane.get_node("Dummy25")
	var dmg: Damageable = d2.get_damageable()
	var frames: Array[int] = [-1, -1]
	dmg.eliminated.connect(func(_e: DamageEvent) -> void: frames[0] = Engine.get_physics_frames())
	dmg.health_changed.connect(func(current: float, _max: float) -> void:
		if current == dmg.health.max_health:
			frames[1] = Engine.get_physics_frames())
	for i: int in 4:
		await shoot_at(d2.global_position + Vector3(0, 1.0, 0))
	check(marker.get_color() == cfg.elimination_color, "elimination colour on the killing shot")
	check(message.visible and message.text == "TARGET DOWN", "TARGET DOWN shown after eliminating a dummy")
	message.advance(cfg.target_down_duration + 0.01)
	check(not message.visible, "TARGET DOWN hidden after its duration")
	await ticks(90) # the killing shot was 7 ticks ago: respawn lands within this wait
	check(dmg.is_alive() and d2.visible and d2.collision_layer != 0 and dmg.health.current == 100.0,
			"dummy back up: visible, hittable, full health")
	check(frames[1] - frames[0] == 90, "dummy respawn exactly 90 ticks after elimination (got %d)" % (frames[1] - frames[0]))
	var mark: int = damage_events.size()
	await shoot_at(d2.global_position + Vector3(0, 1.0, 0))
	check(events_for(dmg.entity_id, mark).size() == 1 and dmg.health.current == 75.0, "respawned dummy takes damage again")


## 20 eliminate-respawn cycles of the player and a dummy (0.1 s respawn delay in a
## second session, so the loop stays short): the object count must not grow.
func _test_cycles_flat() -> void:
	var quick: HealthConfig = (load("res://resources/configuration/health_config.tres") as HealthConfig).duplicate()
	quick.respawn_delay = 0.1
	await start(tree_ref, quick)
	var dummy: Damageable = (main.level.get_node("ShootingLane/Dummy11") as TrainingDummy).get_damageable()
	var counts: Array[int] = []
	var total: int = 0
	for cycle: int in 20:
		for victim: Damageable in [player.get_damageable(), dummy]:
			main.damage_system.apply_flat(victim, 1000.0, DamageSystem.ENVIRONMENT_ID, DamageSystem.ENVIRONMENT_NAME)
		await ticks(5)
		# Count, then drop the recorded events so the test itself holds no objects.
		total += eliminations.size()
		eliminations.clear()
		damage_events.clear()
		if cycle == 1 or cycle == 19:
			counts.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
	check(total == 40 and player.is_alive() and dummy.is_alive(), "40 eliminations, both back up (got %d)" % total)
	check(counts.size() == 2 and counts[1] <= counts[0], "object count flat over 20 cycles (%s)" % [counts])
	await finish()
