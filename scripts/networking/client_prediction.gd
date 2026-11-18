class_name ClientPrediction
extends RefCounted
## Client only: local-player prediction and reconciliation (architecture §13.3).
## The client simulates its own quantised intents immediately. Each intent and
## the state after it are kept by sequence number. When a snapshot acknowledges
## sequence N, the server's state is compared with the stored prediction for N.
## If the position differs by more than correction_epsilon (or any flag
## differs), the server state is applied and every newer pending intent is
## replayed with presentation signals blocked. The visual difference is hidden
## by an offset on the Visual node that decays (or snapped when above
## snap_threshold). Runs inside the physics step only.

var corrections: int = 0
var snaps: int = 0
var replayed_ticks: int = 0
## Largest prediction error seen at an acknowledged sequence (m).
var max_error: float = 0.0
var compared: int = 0
var visual_offset: Vector3 = Vector3.ZERO

var _player: Player
var _config: NetworkConfig
var _seqs: PackedInt64Array = []
var _intents: Array[PlayerIntent] = []
var _states: Array[PlayerSimState] = []
var _newest: int = 0
var _captured: int = 0
var _acked: int = 0
var _delta: float


func _init(player: Player, config: NetworkConfig) -> void:
	_player = player
	_config = config
	_delta = 1.0 / config.tick_rate
	_seqs.resize(config.prediction_buffer)
	_seqs.fill(0)
	for i: int in config.prediction_buffer:
		_intents.append(PlayerIntent.new())
		_states.append(PlayerSimState.new())


## Before the player simulates sequence `seq` with `intent`.
func record_intent(seq: int, intent: PlayerIntent) -> void:
	capture_latest()
	var slot: int = seq % _seqs.size()
	_seqs[slot] = seq
	_intents[slot].copy_from(intent)
	_newest = seq


## Stores the state after the newest simulated intent (once).
func capture_latest() -> void:
	if _newest > _captured:
		_states[_newest % _seqs.size()].capture(_player)
		_captured = _newest


## The server's state after it applied sequence `ack`. Returns true when a
## correction (restore + replay) happened.
func reconcile(ack: int, server_state: PlayerSimState) -> bool:
	capture_latest()
	if ack <= _acked or ack > _newest:
		return false # old, reordered, or nothing acknowledged yet
	_acked = ack
	var slot: int = ack % _seqs.size()
	var known: bool = _seqs[slot] == ack
	if known:
		var predicted: PlayerSimState = _states[slot]
		var error: float = predicted.position.distance_to(server_state.position)
		compared += 1
		max_error = maxf(max_error, error)
		if error <= _config.correction_epsilon and predicted.flags_match(server_state):
			return false
	var before: Vector3 = _player.global_position
	_player.apply_sim_state(server_state)
	_player.set_presentation_muted(true)
	for seq: int in range(ack + 1, _newest + 1):
		var s: int = seq % _seqs.size()
		if _seqs[s] != seq:
			continue # fell out of the ring (more than prediction_buffer pending)
		_player.simulate(_intents[s], _delta)
		_states[s].capture(_player)
		replayed_ticks += 1
	_player.set_presentation_muted(false)
	_player.reset_physics_interpolation()
	corrections += 1
	var jump: Vector3 = before - _player.global_position + visual_offset
	if jump.length() > _config.snap_threshold:
		visual_offset = Vector3.ZERO
		snaps += 1
	else:
		visual_offset = jump
	_player.set_visual_offset(visual_offset)
	return true


## Per rendered frame: the hidden correction fades out.
func decay(delta: float) -> void:
	if visual_offset == Vector3.ZERO:
		return
	visual_offset *= exp(-_config.smoothing_rate * delta)
	if visual_offset.length() < 0.0005:
		visual_offset = Vector3.ZERO
	_player.set_visual_offset(visual_offset)


func pending() -> int:
	return _newest - _acked
