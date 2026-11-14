class_name LocomotionState
extends RefCounted
## Locomotion states and the pure resolver that picks one.
##
## Two-layer design: this enum is the mutually exclusive locomotion layer.
## Aiming is NOT a locomotion state; it is a separate flag (see
## LocomotionStateMachine.is_aiming) that combines with any of these states.
## Landing is a transient: the airborne -> grounded transition emits `landed`
## and resolves into the correct ground state in the same tick.

enum State { IDLE, WALKING, RUNNING, CROUCHING, JUMPING, FALLING }


static func resolve(is_grounded: bool, horizontal_speed: float, vertical_velocity: float,
		is_crouched: bool, wants_run: bool, idle_speed_threshold: float) -> State:
	if not is_grounded:
		return State.JUMPING if vertical_velocity > 0.0 else State.FALLING
	if is_crouched:
		return State.CROUCHING
	if horizontal_speed <= idle_speed_threshold:
		return State.IDLE
	if wants_run:
		return State.RUNNING
	return State.WALKING


static func is_airborne(state: State) -> bool:
	return state == State.JUMPING or state == State.FALLING


static func display_name(state: State) -> String:
	return String(State.keys()[state]).capitalize()
