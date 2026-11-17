class_name LocomotionStateMachine
extends RefCounted
## Tracks the current locomotion state and the aiming flag, and emits signals on
## change. Holds no node references, so it is testable without a scene tree.

signal state_changed(old_state: LocomotionState.State, new_state: LocomotionState.State)
## Emitted on the airborne -> grounded transition. impact_speed is the downward
## speed (m/s, >= 0) on the last airborne tick; intended for fall damage/sound later.
signal landed(impact_speed: float)
signal aiming_changed(is_aiming: bool)

var state: LocomotionState.State = LocomotionState.State.IDLE
var is_aiming: bool = false
var _last_airborne_vertical_velocity: float = 0.0


## velocity is the body velocity after this tick's move.
func update(is_grounded: bool, velocity: Vector3, is_crouched: bool, wants_run: bool,
		wants_aim: bool, idle_speed_threshold: float) -> void:
	var horizontal_speed: float = Vector2(velocity.x, velocity.z).length()
	var new_state: LocomotionState.State = LocomotionState.resolve(is_grounded,
			horizontal_speed, velocity.y, is_crouched, wants_run, idle_speed_threshold)

	if LocomotionState.is_airborne(new_state):
		_last_airborne_vertical_velocity = velocity.y
	elif LocomotionState.is_airborne(state):
		landed.emit(maxf(-_last_airborne_vertical_velocity, 0.0))
		_last_airborne_vertical_velocity = 0.0

	if new_state != state:
		var old_state: LocomotionState.State = state
		state = new_state
		state_changed.emit(old_state, new_state)

	if wants_aim != is_aiming:
		is_aiming = wants_aim
		aiming_changed.emit(is_aiming)


## Respawn: back to IDLE and not aiming (signals fire only for real changes).
func reset() -> void:
	_last_airborne_vertical_velocity = 0.0
	if state != LocomotionState.State.IDLE:
		var old_state: LocomotionState.State = state
		state = LocomotionState.State.IDLE
		state_changed.emit(old_state, state)
	if is_aiming:
		is_aiming = false
		aiming_changed.emit(false)


func save_state(sim_state: PlayerSimState) -> void:
	sim_state.locomotion = state
	sim_state.aiming = is_aiming
	sim_state.last_airborne_vertical_velocity = _last_airborne_vertical_velocity


## State restore (prediction replay): sets the fields without emitting signals.
func load_state(sim_state: PlayerSimState) -> void:
	state = sim_state.locomotion
	is_aiming = sim_state.aiming
	_last_airborne_vertical_velocity = sim_state.last_airborne_vertical_velocity
