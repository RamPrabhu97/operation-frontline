extends "res://tests/test_case.gd"
## Phase 3A: health and damage core, without a scene tree. HealthConfig values,
## weapon damage, hit-zone boundaries (standing and crouched), HealthState
## clamping, overkill and once-per-life elimination.

const Z = HitZone.Zone

var cfg: HealthConfig = load("res://resources/configuration/health_config.tres")
var move_cfg: PlayerMovementConfig = load("res://resources/configuration/player_movement_config.tres")
var rifle: WeaponDefinition = load("res://resources/weapons/rifle.tres")
var pistol: WeaponDefinition = load("res://resources/weapons/pistol.tres")


func run(_tree: SceneTree) -> void:
	_test_config()
	_test_zones()
	_test_health_state()
	_test_time_to_kill()


func _test_config() -> void:
	check(cfg.get_validation_errors().is_empty(), "health config valid %s" % [cfg.get_validation_errors()])
	check(cfg.max_health == 100.0 and cfg.respawn_delay == 3.0, "max health 100, respawn 3.0 s")
	check(cfg.head_multiplier == 2.0 and cfg.body_multiplier == 1.0 and cfg.legs_multiplier == 0.75,
			"multipliers head 2.0 / body 1.0 / legs 0.75")
	check(cfg.legs_top == 0.35 and cfg.body_top == 0.8, "zone boundaries 0.35 / 0.8 of capsule height")
	check(rifle.damage_per_shot == 25.0 and pistol.damage_per_shot == 35.0, "rifle 25, pistol 35 per shot")
	var broken: HealthConfig = cfg.duplicate()
	broken.body_top = 0.3
	check(not broken.get_validation_errors().is_empty(), "inverted zone boundaries are flagged")


func _test_zones() -> void:
	const EPS: float = 0.001
	# [capsule height, label] for standing and crouched; feet at y = 2.0 to prove the origin is used.
	for entry: Array in [[move_cfg.standing_height, "standing"], [move_cfg.crouch_height, "crouched"]]:
		var height: float = entry[0]
		var feet: float = 2.0
		var legs_top: float = feet + height * cfg.legs_top
		var body_top: float = feet + height * cfg.body_top
		check(HitZoneMath.classify(feet + 0.05, feet, height, cfg) == Z.LEGS, "%s: ankle is legs" % entry[1])
		check(HitZoneMath.classify(legs_top - EPS, feet, height, cfg) == Z.LEGS, "%s: just below legs_top is legs" % entry[1])
		check(HitZoneMath.classify(legs_top + EPS, feet, height, cfg) == Z.BODY, "%s: just above legs_top is body" % entry[1])
		check(HitZoneMath.classify(body_top - EPS, feet, height, cfg) == Z.BODY, "%s: just below body_top is body" % entry[1])
		check(HitZoneMath.classify(body_top + EPS, feet, height, cfg) == Z.HEAD, "%s: just above body_top is head" % entry[1])
		check(HitZoneMath.classify(feet + height - EPS, feet, height, cfg) == Z.HEAD, "%s: crown is head" % entry[1])
	# Crouching moves the absolute boundary: a 1.0 m-high hit is body standing, head crouched.
	check(HitZoneMath.classify(1.0, 0.0, move_cfg.standing_height, cfg) == Z.BODY
			and HitZoneMath.classify(1.0, 0.0, move_cfg.crouch_height, cfg) == Z.HEAD,
			"same absolute height: body when standing, head when crouched")
	check(HitZoneMath.multiplier(Z.HEAD, cfg) == 2.0 and HitZoneMath.multiplier(Z.BODY, cfg) == 1.0
			and HitZoneMath.multiplier(Z.LEGS, cfg) == 0.75 and HitZoneMath.multiplier(Z.NONE, cfg) == 1.0,
			"zone multipliers (NONE = 1.0 for hazards)")


func _test_health_state() -> void:
	var h: HealthState = HealthState.new(cfg.max_health)
	check(h.current == 100.0 and h.alive, "starts full and alive")
	check(h.apply_damage(30.0) == 30.0 and h.current == 70.0, "damage subtracts")
	check(h.apply_damage(-10.0) == 0.0 and h.apply_damage(NAN) == 0.0 and h.current == 70.0,
			"negative and NaN damage ignored (never heals, never above max)")
	check(h.apply_damage(500.0) == 70.0 and h.current == 0.0 and not h.alive,
			"overkill: applied clamped to the remaining 70, health 0, eliminated")
	check(h.apply_damage(25.0) == 0.0 and h.current == 0.0 and not h.alive, "damage to the dead changes nothing")
	h.reset()
	check(h.current == 100.0 and h.alive, "reset restores full health and alive")
	var f: HealthState = HealthState.new(100.0)
	f.apply_damage(33.3)
	check(is_equal_approx(f.current, 66.7) and ceili(f.current) == 67, "health is a float; HUD value ceil() = 67")


func _test_time_to_kill() -> void:
	check(_shots_to_kill(rifle, Z.BODY) == 4, "4 rifle body shots eliminate 100 health")
	check(_shots_to_kill(pistol, Z.BODY) == 3, "3 pistol body shots eliminate 100 health")
	check(rifle.damage_per_shot * HitZoneMath.multiplier(Z.HEAD, cfg) == 50.0, "rifle headshot does 50")
	check(_shots_to_kill(rifle, Z.HEAD) == 2 and _shots_to_kill(rifle, Z.LEGS) == 6, "rifle: 2 head, 6 legs")


func _shots_to_kill(definition: WeaponDefinition, zone: HitZone.Zone) -> int:
	var h: HealthState = HealthState.new(cfg.max_health)
	var shots: int = 0
	while h.alive and shots < 100:
		h.apply_damage(definition.damage_per_shot * HitZoneMath.multiplier(zone, cfg))
		shots += 1
	return shots
