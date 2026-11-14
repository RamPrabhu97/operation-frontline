class_name LocalInputSource
extends IntentSource
## Reads the InputMap for the locally controlled player and fills a PlayerIntent.
## This is the only gameplay script that reads movement/action input.

@export var look_input: LookInput


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	if look_input == null:
		push_error("LocalInputSource: look_input is not assigned.")


func fill_intent(intent: PlayerIntent) -> void:
	# get_vector normalises, so diagonals are never faster than straight lines.
	intent.move = Input.get_vector(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT,
			InputActions.MOVE_FORWARD, InputActions.MOVE_BACK)
	intent.wants_run = Input.is_action_pressed(InputActions.RUN)
	intent.wants_crouch = Input.is_action_pressed(InputActions.CROUCH)
	# Called from the physics tick, so "just pressed" is per physics frame.
	intent.wants_jump = Input.is_action_just_pressed(InputActions.JUMP)
	intent.wants_aim = Input.is_action_pressed(InputActions.AIM)
	if look_input != null:
		intent.look_yaw = look_input.yaw
		intent.look_pitch = look_input.pitch
