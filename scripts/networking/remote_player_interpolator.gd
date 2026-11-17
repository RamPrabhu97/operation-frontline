class_name RemotePlayerInterpolator
extends RefCounted
## Client only: draws one remote player from buffered snapshot samples at a
## render tick interpolation_delay behind the snapshot timeline. Position and
## yaw are interpolated between the two surrounding samples; stance, aim and
## locomotion come from the older one. Late snapshots: extrapolate with the last
## velocity for at most max_extrapolation_ticks, then hold. Samples are kept
## sorted by tick (reordered packets are inserted in place, duplicates and
## too-old ones dropped) and the render tick never decreases.

const CAPACITY: int = 32

class Sample:
	var tick: int = 0
	var position: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var velocity: Vector3 = Vector3.ZERO
	var crouched: bool = false
	var aiming: bool = false
	var on_floor: bool = true
	var locomotion: LocomotionState.State = LocomotionState.State.IDLE

var player: Player
## The tick drawn last (monotonic).
var render_tick: float = -1.0
var extrapolated_frames: int = 0

var _samples: Array[Sample] = []
var _spare: Array[Sample] = []
var _max_extrapolation: float
var _tick_rate: float


func _init(remote_player: Player, max_extrapolation_ticks: float, tick_rate: int) -> void:
	player = remote_player
	_max_extrapolation = max_extrapolation_ticks
	_tick_rate = float(tick_rate)


func sample_count() -> int:
	return _samples.size()


func push(tick: int, record: NetSnapshotCodec.PlayerRecord) -> void:
	if (not _samples.is_empty() and tick <= _samples[0].tick) or tick <= floori(render_tick) - 1:
		return # older than anything still needed
	var index: int = _samples.size()
	while index > 0 and _samples[index - 1].tick >= tick:
		if _samples[index - 1].tick == tick:
			return # duplicate
		index -= 1
	var sample: Sample = _spare.pop_back() if not _spare.is_empty() else Sample.new()
	sample.tick = tick
	sample.position = record.position
	sample.yaw = record.yaw
	sample.velocity = record.velocity
	sample.crouched = record.crouched
	sample.aiming = record.aiming
	sample.on_floor = record.on_floor
	sample.locomotion = record.locomotion
	_samples.insert(index, sample)
	if _samples.size() > CAPACITY:
		_spare.append(_samples.pop_front())


## Draws the player at `tick` (clamped so it never goes backwards).
func update(tick: float) -> void:
	if _samples.is_empty():
		return
	render_tick = maxf(render_tick, tick)
	# Drop samples no longer needed (keep the one just before the render tick).
	while _samples.size() > 2 and _samples[1].tick <= render_tick:
		_spare.append(_samples.pop_front())
	var a: Sample = _samples[0]
	if render_tick <= a.tick:
		_show(a, a.position, a.yaw)
		return
	if _samples.size() >= 2 and render_tick <= _samples[1].tick:
		var b: Sample = _samples[1]
		var t: float = (render_tick - a.tick) / float(b.tick - a.tick)
		_show(a, a.position.lerp(b.position, t), lerp_angle(a.yaw, b.yaw, t))
		return
	var newest: Sample = _samples[_samples.size() - 1]
	var ahead: float = minf(render_tick - newest.tick, _max_extrapolation)
	extrapolated_frames += 1
	var velocity: Vector3 = newest.velocity
	if newest.on_floor:
		velocity.y = 0.0
	_show(newest, newest.position + velocity * (ahead / _tick_rate), newest.yaw)


func _show(state: Sample, position: Vector3, yaw: float) -> void:
	player.show_network_state(position, yaw, state.crouched, state.aiming, state.locomotion)
