extends "res://tests/test_case.gd"
## Config resources load, have the right types and sane values; InputMap is complete.

const MOVEMENT_PATH: String = "res://resources/configuration/player_movement_config.tres"
const CAMERA_PATH: String = "res://resources/configuration/camera_config.tres"
## Clearance under CrawlRoof in the test level.
const CRAWL_GAP_CLEARANCE: float = 1.2


func run(_tree: SceneTree) -> void:
	var movement: PlayerMovementConfig = load(MOVEMENT_PATH) as PlayerMovementConfig
	var camera: CameraConfig = load(CAMERA_PATH) as CameraConfig
	check(movement != null, "movement config loads as PlayerMovementConfig")
	check(camera != null, "camera config loads as CameraConfig")
	if movement == null or camera == null:
		return
	check(movement.get_validation_errors().is_empty(),
			"movement config valid: %s" % ", ".join(movement.get_validation_errors()))
	check(camera.get_validation_errors().is_empty(),
			"camera config valid: %s" % ", ".join(camera.get_validation_errors()))
	check(movement.crouch_speed < movement.walk_speed and movement.walk_speed < movement.run_speed,
			"crouch < walk < run speed")
	check(movement.crouch_height < CRAWL_GAP_CLEARANCE and movement.standing_height > CRAWL_GAP_CLEARANCE,
			"crawl gap fits crouched but not standing")
	var apex: float = movement.jump_velocity * movement.jump_velocity / (2.0 * movement.gravity)
	check(apex > 0.5 and apex < 1.0, "jump apex %.2f m clears 0.5 m block but not 1.0 m" % apex)

	check(movement.max_step_height > 0.3 and movement.max_step_height < 0.5,
			"step height %.2f walks the 0.3 m step but not the 0.5 m block" % movement.max_step_height)

	for action: StringName in InputActions.ALL:
		check(InputMap.has_action(action), "InputMap has action '%s'" % action)
	check(InputMap.action_get_events(InputActions.CROUCH).size() >= 2, "crouch has Ctrl and C bindings")

	check(ProjectSettings.get_setting("physics/common/physics_ticks_per_second") == 30, "physics at 30 Hz")
	check(ProjectSettings.get_setting("application/run/max_fps") == 30, "max_fps is 30")
	check(ProjectSettings.get_setting("physics/common/physics_interpolation") == true, "physics interpolation on")
	check(ProjectSettings.get_setting("rendering/renderer/rendering_method") == "gl_compatibility",
			"Compatibility renderer")
