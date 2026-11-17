class_name LocalInputSource
extends IntentSource
## Reads the InputMap for the locally controlled player and fills a PlayerIntent.
## This is the only gameplay script that reads movement/action input.

@export var look_input: LookInput
## Same resource the Player uses; only crouch_is_toggle is read here.
@export var movement_config: PlayerMovementConfig
## Source of the crosshair ray (aim_origin/aim_direction).
@export var camera_rig: CameraRig

## Crouch stance requested in toggle mode (unused in hold mode).
var _crouch_toggled: bool = false
## A fire press that began while the mouse was released (e.g. the recapture
## click) stays blocked until the button is let go.
var _fire_blocked: bool = true


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	if look_input == null:
		push_error("LocalInputSource: look_input is not assigned.")
	if movement_config == null:
		push_error("LocalInputSource: movement_config is not assigned.")
	if camera_rig == null:
		push_error("LocalInputSource: camera_rig is not assigned.")


## Turns crouch button state into wants_crouch. Pure, so it is unit-tested and can
## be reused by later input sources (e.g. a touch crouch button).
## Returns Vector2i(wants_crouch, new_toggled_state) as 0/1 values.
static func resolve_crouch(is_toggle: bool, held: bool, just_pressed: bool, toggled: bool) -> Vector2i:
	if not is_toggle:
		return Vector2i(int(held), 0)
	var new_toggled: bool = (not toggled) if just_pressed else toggled
	return Vector2i(int(new_toggled), int(new_toggled))


## Turns fire button state into wants_fire. Fire is ignored while the mouse is
## released, and a press that started then stays ignored until released, so the
## click that recaptures the mouse never fires. Pure and unit-tested.
## Returns Vector2i(wants_fire, new_blocked_state) as 0/1 values.
static func resolve_fire(held: bool, mouse_captured: bool, blocked: bool) -> Vector2i:
	if not mouse_captured:
		return Vector2i(0, 1)
	if held and blocked:
		return Vector2i(0, 1)
	return Vector2i(int(held), 0)


func fill_intent(intent: PlayerIntent) -> void:
	# get_vector normalises, so diagonals are never faster than straight lines.
	intent.move = Input.get_vector(InputActions.MOVE_LEFT, InputActions.MOVE_RIGHT,
			InputActions.MOVE_FORWARD, InputActions.MOVE_BACK)
	intent.wants_run = Input.is_action_pressed(InputActions.RUN)
	# Called from the physics tick, so "just pressed" is per physics frame.
	var crouch: Vector2i = resolve_crouch(
			movement_config != null and movement_config.crouch_is_toggle,
			Input.is_action_pressed(InputActions.CROUCH),
			Input.is_action_just_pressed(InputActions.CROUCH), _crouch_toggled)
	intent.wants_crouch = crouch.x == 1
	_crouch_toggled = crouch.y == 1
	intent.wants_jump = Input.is_action_just_pressed(InputActions.JUMP)
	intent.wants_aim = Input.is_action_pressed(InputActions.AIM)
	var fire: Vector2i = resolve_fire(Input.is_action_pressed(InputActions.FIRE),
			Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, _fire_blocked)
	intent.wants_fire = fire.x == 1
	_fire_blocked = fire.y == 1
	intent.wants_reload = Input.is_action_just_pressed(InputActions.RELOAD)
	intent.requested_weapon_slot = WeaponInventory.NO_SLOT
	if Input.is_action_just_pressed(InputActions.WEAPON_PRIMARY):
		intent.requested_weapon_slot = 0
	elif Input.is_action_just_pressed(InputActions.WEAPON_SECONDARY):
		intent.requested_weapon_slot = 1
	if look_input != null:
		intent.look_yaw = look_input.yaw
		intent.look_pitch = look_input.pitch
	if camera_rig != null:
		intent.aim_origin = camera_rig.get_aim_origin()
		intent.aim_direction = camera_rig.get_aim_direction()


## Respawn: crouch toggle off, and fire stays blocked until the button is released.
func reset_held_state() -> void:
	_crouch_toggled = false
	_fire_blocked = true
