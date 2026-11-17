class_name LookInput
extends Node
## Converts pointer motion into an accumulated look yaw/pitch (radians).
## Client-only. The only way look reaches the simulation is through
## PlayerIntent.look_yaw/look_pitch, copied by LocalInputSource each tick.
## Future touch/gamepad look feeds add_look_delta() the same way.

@export var camera_config: CameraConfig

var yaw: float = 0.0
var pitch: float = 0.0


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	if camera_config == null:
		push_error("LookInput: camera_config is not assigned.")
		set_process_unhandled_input(false)


func _unhandled_input(event: InputEvent) -> void:
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion == null:
		return
	# Look is ignored while the mouse is released (menus, alt-tab, Escape).
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	add_look_delta(motion.screen_relative)


## Applies a look delta in pixels, using normal or aim sensitivity.
func add_look_delta(delta_pixels: Vector2) -> void:
	var sensitivity: float = camera_config.mouse_sensitivity
	if Input.is_action_pressed(InputActions.AIM):
		sensitivity *= camera_config.aim_sensitivity_multiplier
	var result: Vector2 = LookMath.apply_delta(yaw, pitch, delta_pixels, sensitivity,
			camera_config.pitch_min_degrees, camera_config.pitch_max_degrees)
	yaw = result.x
	pitch = result.y


## Respawn/spawn: look along the given yaw with a level pitch.
func face(new_yaw: float) -> void:
	yaw = new_yaw
	pitch = 0.0
