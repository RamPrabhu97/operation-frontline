class_name PlayerIntent
extends RefCounted
## What a player wants to do for one simulation tick. Plain data only.
##
## The movement simulation consumes this object and never reads Input directly.
## Today it is filled by LocalInputSource; later the server fills it from
## network packets and touch controls fill it on mobile. Values are untrusted:
## the simulation clamps/validates them (e.g. move is length-limited to 1).

## Strafe (x, +right) and forward/back (y, -forward), like Input.get_vector().
var move: Vector2 = Vector2.ZERO
var wants_run: bool = false
var wants_crouch: bool = false
## True only on the tick the jump was pressed (an edge, not a held state).
var wants_jump: bool = false
var wants_aim: bool = false
## Look direction in radians. Yaw is the basis for camera-relative movement.
var look_yaw: float = 0.0
var look_pitch: float = 0.0
## Fire button held this tick (fresh presses are detected by the weapon simulation).
var wants_fire: bool = false
## True only on the tick reload was pressed (edge).
var wants_reload: bool = false
## Weapon slot requested this tick (edge), or -1 for none.
var requested_weapon_slot: int = -1
## Crosshair ray from the client camera: world origin and unit direction.
var aim_origin: Vector3 = Vector3.ZERO
var aim_direction: Vector3 = Vector3.FORWARD


func copy_from(other: PlayerIntent) -> void:
	move = other.move
	wants_run = other.wants_run
	wants_crouch = other.wants_crouch
	wants_jump = other.wants_jump
	wants_aim = other.wants_aim
	look_yaw = other.look_yaw
	look_pitch = other.look_pitch
	wants_fire = other.wants_fire
	wants_reload = other.wants_reload
	requested_weapon_slot = other.requested_weapon_slot
	aim_origin = other.aim_origin
	aim_direction = other.aim_direction


## Clears actions but keeps the look direction and aim ray (used when input is suspended).
func clear_actions() -> void:
	move = Vector2.ZERO
	wants_run = false
	wants_crouch = false
	wants_jump = false
	wants_aim = false
	wants_fire = false
	wants_reload = false
	requested_weapon_slot = -1


## Respawn/spawn: no actions, looking along the given yaw with a level pitch.
func reset_to_look(yaw: float) -> void:
	clear_actions()
	look_yaw = yaw
	look_pitch = 0.0
