extends "res://tests/test_case.gd"
## SpreadMath: deterministic, inside the cone, seeds differ, state-based spread values.


func run(_tree: SceneTree) -> void:
	var rifle: WeaponDefinition = load("res://resources/weapons/rifle.tres")
	var dir: Vector3 = Vector3(0.3, -0.1, -1.0).normalized()
	var seed_a: int = SpreadMath.make_seed(1, 42)
	check(seed_a == SpreadMath.make_seed(1, 42), "same (peer, shot) gives the same seed")
	check(seed_a != SpreadMath.make_seed(2, 42) and seed_a != SpreadMath.make_seed(1, 43), "seed depends on peer and shot")
	check(SpreadMath.apply_spread(dir, 2.0, seed_a) == SpreadMath.apply_spread(dir, 2.0, seed_a), "same seed, same direction")
	check(SpreadMath.apply_spread(dir, 0.0, seed_a) == dir, "zero spread keeps the direction")

	var max_angle: float = 0.0
	var distinct: Dictionary = {}
	for shot: int in 1000:
		var out: Vector3 = SpreadMath.apply_spread(dir, 2.0, SpreadMath.make_seed(1, shot))
		max_angle = maxf(max_angle, rad_to_deg(out.angle_to(dir)))
		distinct[out] = true
		if not out.is_normalized():
			check(false, "spread output not normalised")
			break
	check(max_angle <= 2.0001, "all directions inside the 2 deg cone (max %.4f)" % max_angle)
	check(max_angle > 1.5, "the cone is actually used (max %.4f)" % max_angle)
	check(distinct.size() > 990, "different seeds give different directions (%d unique)" % distinct.size())
	var straight_up: Vector3 = SpreadMath.apply_spread(Vector3.UP, 2.0, seed_a)
	check(straight_up.is_normalized() and rad_to_deg(straight_up.angle_to(Vector3.UP)) <= 2.0001, "works when aiming straight up")

	var hip: float = SpreadMath.spread_for(rifle, false, false)
	var aim: float = SpreadMath.spread_for(rifle, true, false)
	var hip_moving: float = SpreadMath.spread_for(rifle, false, true)
	check(aim < hip, "aiming tightens spread")
	check_near(hip_moving, hip + rifle.moving_spread_bonus_degrees, 0.0001, "moving widens spread")
	check(SpreadMath.spread_for(rifle, true, true) < hip_moving, "aiming while moving still tighter than hip while moving")
