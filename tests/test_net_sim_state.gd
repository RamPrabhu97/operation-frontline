extends "res://tests/scene_test_case.gd"
## Phase 4A: PlayerSimState capture/apply and replay determinism in the real
## level. capture(apply(s)) is exact. Replaying the same intents from the same
## state gives identical flags and velocities, with positions and yaw equal to
## within TOLERANCE: Jolt's queries differ by ~1 float ulp (measured max
## 1.2e-7 m / 1.2e-7 rad over this route) depending on whether physics frames
## pass between ticks, which scripts cannot control. That is 4 orders of
## magnitude below the 1 mm prediction correction epsilon (handoff §9).
## Covered: rerun from a restored start, restored vs restored, ticked vs all
## ticks in one physics frame (as reconciliation replays), and mid-sequence
## restores (grounded and airborne).

const DT: float = 1.0 / 30.0
const TICKS: int = 150
const TOLERANCE: float = 1e-5

var _intents: Array[PlayerIntent] = []


func run(tree: SceneTree) -> void:
	await start(tree)
	player.set_physics_process(false) # the test drives simulate() itself
	_build_intents()
	var start: PlayerSimState = PlayerSimState.new()
	start.capture(player)
	var live: Array[PlayerSimState] = await _run_ticked()
	check(live.any(func(s: PlayerSimState) -> bool: return not s.on_floor) \
			and live.any(func(s: PlayerSimState) -> bool: return s.crouched) \
			and live.any(func(s: PlayerSimState) -> bool: return s.aiming) \
			and live.any(func(s: PlayerSimState) -> bool: return s.locomotion == LocomotionState.State.RUNNING),
			"the route covers airborne, crouched, aiming and running states")
	start.apply(player)
	var restored: Array[PlayerSimState] = await _run_ticked()
	_check_same(live, restored, 0, "live run vs rerun from the restored start")
	start.apply(player)
	var restored_again: Array[PlayerSimState] = await _run_ticked()
	_check_same(restored, restored_again, 0, "two reruns from the same restored start")
	await tree_ref.physics_frame
	start.apply(player)
	_check_same(restored, _replay_in_one_frame(0), 0, "ticked run vs every tick replayed in one physics frame")
	for k: int in _restore_points(live):
		var label: String = "restore at tick %d (%s)" % [k, "airborne" if not live[k].on_floor else "grounded"]
		await tree_ref.physics_frame
		live[k].apply(player)
		var round_trip: PlayerSimState = PlayerSimState.new()
		round_trip.capture(player)
		check(round_trip.equals(live[k]), "%s: capture(apply(s)) is exact (%s)" % [label, round_trip.diff(live[k])])
		_check_same(live, _replay_in_one_frame(k + 1), k + 1, label + ", then replay in one frame")
	await finish()


## Walk, run while turning, jump, crouch-walk, aim and strafe, then stop.
func _build_intents() -> void:
	for i: int in TICKS:
		var intent: PlayerIntent = PlayerIntent.new()
		intent.look_yaw = wrapf(0.6 - i * 0.02, -PI, PI)
		if i < 30:
			intent.move = Vector2(0, -1)
		elif i < 60:
			intent.move = Vector2(0.4, -0.9).normalized()
			intent.wants_run = true
		elif i < 100:
			intent.move = Vector2(-0.5, -0.5)
		elif i < 130:
			intent.move = Vector2(1, 0)
		intent.wants_jump = i == 40 or i == 70
		intent.wants_crouch = i >= 82 and i < 100
		intent.wants_aim = i >= 100 and i < 125
		_intents.append(intent)


func _run_ticked() -> Array[PlayerSimState]:
	var states: Array[PlayerSimState] = []
	for i: int in TICKS:
		await tree_ref.physics_frame
		player.simulate(_intents[i], DT)
		states.append(_capture())
	return states


## Replays ticks from..TICKS-1 inside the current physics frame.
func _replay_in_one_frame(from: int) -> Array[PlayerSimState]:
	var states: Array[PlayerSimState] = []
	for i: int in range(from, TICKS):
		player.simulate(_intents[i], DT)
		states.append(_capture())
	return states


func _capture() -> PlayerSimState:
	var state: PlayerSimState = PlayerSimState.new()
	state.capture(player)
	return state


## Every tick of `other` (starting at tick `offset`) matches `reference`: flags
## exactly, position/yaw/velocity within TOLERANCE.
func _check_same(reference: Array[PlayerSimState], other: Array[PlayerSimState], offset: int, label: String) -> void:
	var worst: Vector3 = Vector3.ZERO # position, yaw, velocity
	var flags_ok: bool = other.size() == reference.size() - offset
	for i: int in mini(other.size(), reference.size() - offset):
		var a: PlayerSimState = reference[i + offset]
		var b: PlayerSimState = other[i]
		worst = worst.max(Vector3(a.position.distance_to(b.position), absf(angle_difference(a.yaw, b.yaw)),
				a.velocity.distance_to(b.velocity)))
		flags_ok = flags_ok and a.flags_match(b)
	check(flags_ok, "%s: every discrete flag identical" % label)
	check(worst.x <= TOLERANCE and worst.y <= TOLERANCE and worst.z <= TOLERANCE,
			"%s: position/yaw/velocity within %s (worst %s)" % [label, str(TOLERANCE), str(worst)])


## A few grounded and airborne ticks to restore from.
func _restore_points(states: Array[PlayerSimState]) -> Array[int]:
	var points: Array[int] = [10, 35]
	for i: int in range(40, 60):
		if not states[i].on_floor:
			points.append(i + 2)
			break
	points.append_array([90, 110])
	return points
