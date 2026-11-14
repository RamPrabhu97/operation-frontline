extends "res://tests/test_case.gd"
## Pure movement math: speeds, acceleration, diagonals, jumping rules, facing.

const DT: float = 1.0 / 30.0


func run(_tree: SceneTree) -> void:
	var cfg: PlayerMovementConfig = load("res://resources/configuration/player_movement_config.tres")
	var walk: float = MovementMath.target_speed(cfg, false, false, false)
	var run_speed: float = MovementMath.target_speed(cfg, false, true, false)
	var crouch: float = MovementMath.target_speed(cfg, true, false, false)
	check(crouch < walk and walk < run_speed, "crouch < walk < run target speed")
	check_near(MovementMath.target_speed(cfg, true, true, false), crouch, 0.0001,
			"crouch while running gives crouch speed")
	check(MovementMath.target_speed(cfg, false, false, true) < walk, "aiming slows movement")

	# Diagonal input is never faster than straight input.
	check_near(MovementMath.wish_direction(Vector2(1, 1), 0.0).length(), 1.0, 0.0001,
			"raw diagonal clamped to length 1")
	check_near(MovementMath.wish_direction(Vector2(1, -1).normalized(), 0.7).length(), 1.0, 0.0001,
			"normalised diagonal length 1")
	# Camera-relative: forward (y = -1) with yaw 90 deg points to world -X.
	var forward_left: Vector3 = MovementMath.wish_direction(Vector2(0, -1), PI / 2.0)
	check(forward_left.distance_to(Vector3(-1, 0, 0)) < 0.0001, "forward is camera-relative")

	# Acceleration reaches the target and never overshoots; it is not instant.
	var v: Vector3 = Vector3.ZERO
	var target: Vector3 = Vector3(0, 0, -walk)
	v = MovementMath.step_horizontal(v, target, cfg.ground_acceleration, cfg.ground_deceleration, DT)
	check(v.length() < walk, "no instant velocity snap")
	var ticks: int = 1
	while v.distance_to(target) > 0.0001 and ticks < 100:
		v = MovementMath.step_horizontal(v, target, cfg.ground_acceleration, cfg.ground_deceleration, DT)
		ticks += 1
	check(v.distance_to(target) <= 0.0001, "acceleration reaches walk speed")
	check(ticks == ceili(walk / (cfg.ground_acceleration * DT)), "acceleration takes expected ticks (%d)" % ticks)
	ticks = 0
	while v.length() > 0.0 and ticks < 100:
		v = MovementMath.step_horizontal(v, Vector3.ZERO, cfg.ground_acceleration, cfg.ground_deceleration, DT)
		ticks += 1
	check(v.is_zero_approx() and ticks > 1, "deceleration reaches zero over several ticks")

	# Gravity and fall-speed limit.
	var vy: float = 0.0
	for _i: int in 200:
		vy = MovementMath.apply_gravity(vy, cfg.gravity, cfg.max_fall_speed, DT)
	check_near(vy, -cfg.max_fall_speed, 0.0001, "fall speed capped")

	# Jump rules.
	check(MovementMath.can_jump(true, false, false), "can jump from ground")
	check(not MovementMath.can_jump(false, false, false), "cannot jump without ground support")
	check(not MovementMath.can_jump(true, false, true), "no second jump before landing")
	check(not MovementMath.can_jump(true, true, false), "cannot jump while crouched")

	# Facing.
	check_near(MovementMath.yaw_for_direction(Vector3(0, 0, -1)), 0.0, 0.0001, "facing -Z is yaw 0")
	check_near(MovementMath.yaw_for_direction(Vector3(1, 0, 0)), -PI / 2.0, 0.0001, "facing +X is yaw -90")
	var yaw: float = MovementMath.approach_yaw(0.0, 1.0, cfg.turn_rate, DT)
	check(yaw > 0.0 and yaw < 1.0, "facing turns smoothly, not instantly")
	check(absf(MovementMath.approach_yaw(3.0, -3.0, cfg.turn_rate, DT)) > 3.0, "turns along shortest arc")
