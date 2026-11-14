extends "res://tests/test_case.gd"
## Locomotion resolver rules and the state machine's landing/aiming signals.

const S = LocomotionState.State
const IDLE_THRESHOLD: float = 0.1


func run(_tree: SceneTree) -> void:
	_test_resolver()
	_test_state_machine()


func _test_resolver() -> void:
	var r: Callable = LocomotionState.resolve
	check(r.call(true, 0.0, 0.0, false, false, IDLE_THRESHOLD) == S.IDLE, "still on ground is IDLE")
	check(r.call(true, 3.0, 0.0, false, false, IDLE_THRESHOLD) == S.WALKING, "moving is WALKING")
	check(r.call(true, 6.0, 0.0, false, true, IDLE_THRESHOLD) == S.RUNNING, "moving + run is RUNNING")
	check(r.call(true, 0.0, 0.0, false, true, IDLE_THRESHOLD) == S.IDLE, "run held but still is IDLE")
	# No running while crouched, whatever the run input says.
	check(r.call(true, 6.0, 0.0, true, true, IDLE_THRESHOLD) == S.CROUCHING, "crouch + run is CROUCHING")
	check(r.call(true, 0.0, 0.0, true, false, IDLE_THRESHOLD) == S.CROUCHING, "crouched idle is CROUCHING")
	check(r.call(false, 3.0, 4.0, false, false, IDLE_THRESHOLD) == S.JUMPING, "rising is JUMPING")
	check(r.call(false, 3.0, -1.0, false, true, IDLE_THRESHOLD) == S.FALLING, "descending is FALLING")
	check(r.call(false, 0.0, 0.0, true, false, IDLE_THRESHOLD) == S.FALLING, "airborne crouch is FALLING")


func _test_state_machine() -> void:
	var machine: LocomotionStateMachine = LocomotionStateMachine.new()
	var landings: Array[float] = []
	var changes: Array = []
	machine.landed.connect(func(speed: float) -> void: landings.append(speed))
	machine.state_changed.connect(func(_old: int, new_state: int) -> void: changes.append(new_state))

	machine.update(false, Vector3(0, 4, 0), false, false, false, IDLE_THRESHOLD)
	check(machine.state == S.JUMPING, "machine enters JUMPING")
	machine.update(false, Vector3(0, -6, 0), false, false, false, IDLE_THRESHOLD)
	check(machine.state == S.FALLING, "machine enters FALLING")
	# Landing while moving with run held resolves straight to RUNNING.
	machine.update(true, Vector3(5, 0, 0), false, true, false, IDLE_THRESHOLD)
	check(machine.state == S.RUNNING, "landing resolves to RUNNING")
	check(landings.size() == 1, "landed emitted once")
	if landings.size() == 1:
		check_near(landings[0], 6.0, 0.001, "impact speed is last airborne fall speed")
	machine.update(true, Vector3.ZERO, true, false, false, IDLE_THRESHOLD)
	check(machine.state == S.CROUCHING, "landed then crouched is CROUCHING")
	check(landings.size() == 1, "no extra landed while grounded")
	check(changes == [S.JUMPING, S.FALLING, S.RUNNING, S.CROUCHING], "state_changed sequence")

	# Aiming is a flag valid alongside every locomotion state.
	var aiming_events: Array = []
	machine.aiming_changed.connect(func(aiming: bool) -> void: aiming_events.append(aiming))
	var cases: Array = [
		[true, Vector3.ZERO, false, false, S.IDLE],
		[true, Vector3(3, 0, 0), false, false, S.WALKING],
		[true, Vector3(6, 0, 0), false, true, S.RUNNING],
		[true, Vector3(1, 0, 0), true, false, S.CROUCHING],
		[false, Vector3(0, 3, 0), false, false, S.JUMPING],
		[false, Vector3(0, -3, 0), false, false, S.FALLING],
	]
	for c: Array in cases:
		machine.update(c[0], c[1], c[2], c[3], true, IDLE_THRESHOLD)
		check(machine.is_aiming and machine.state == c[4],
				"aiming valid in %s" % LocomotionState.display_name(c[4]))
	check(aiming_events == [true], "aiming_changed emitted once when aim starts")
