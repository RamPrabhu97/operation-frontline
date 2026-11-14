extends "res://tests/test_case.gd"
## Look clamping/wrapping/no drift and camera aim-blend endpoints.


func run(_tree: SceneTree) -> void:
	var cam: CameraConfig = load("res://resources/configuration/camera_config.tres")
	var sens: float = cam.mouse_sensitivity
	var lo: float = cam.pitch_min_degrees
	var hi: float = cam.pitch_max_degrees

	var down: Vector2 = LookMath.apply_delta(0.0, 0.0, Vector2(0, 100000), sens, lo, hi)
	check_near(down.y, deg_to_rad(lo), 0.0001, "pitch clamps at minimum")
	var up: Vector2 = LookMath.apply_delta(0.0, 0.0, Vector2(0, -100000), sens, lo, hi)
	check_near(up.y, deg_to_rad(hi), 0.0001, "pitch clamps at maximum")
	var turned: Vector2 = LookMath.apply_delta(0.0, 0.0, Vector2(100000, 0), sens, lo, hi)
	check(turned.x >= -PI and turned.x < PI, "yaw stays wrapped")
	var right: Vector2 = LookMath.apply_delta(0.0, 0.0, Vector2(10, 0), sens, lo, hi)
	check(right.x < 0.0, "mouse right turns right (negative yaw)")

	# No drift: many small back-and-forth moves return to the start.
	var look: Vector2 = Vector2(0.3, 0.1)
	for _i: int in 1000:
		look = LookMath.apply_delta(look.x, look.y, Vector2(7, -3), sens, lo, hi)
		look = LookMath.apply_delta(look.x, look.y, Vector2(-7, 3), sens, lo, hi)
	check(look.distance_to(Vector2(0.3, 0.1)) < 0.0001, "no accumulated look drift")

	# Aim blend endpoints.
	check_near(cam.distance_at(0.0), cam.normal_distance, 0.0001, "distance at weight 0 is normal")
	check_near(cam.distance_at(1.0), cam.aim_distance, 0.0001, "distance at weight 1 is aim")
	check_near(cam.fov_at(0.0), cam.normal_fov, 0.0001, "fov at weight 0 is normal")
	check_near(cam.fov_at(1.0), cam.aim_fov, 0.0001, "fov at weight 1 is aim")
	check_near(cam.shoulder_offset_at(1.0), cam.aim_shoulder_offset, 0.0001, "shoulder at weight 1 is aim")
	var mid: float = cam.fov_at(0.5)
	check(mid < cam.normal_fov and mid > cam.aim_fov, "fov blends between modes")
	check(cam.aim_sensitivity_multiplier < 1.0, "aim lowers look sensitivity")
