class_name NetworkConditionSimulator
extends RefCounted
## DEBUG ONLY (--sim-latency=MS, --sim-jitter=MS, --sim-loss=PERCENT): delays
## this process's outgoing packets by latency +/- jitter and drops unreliable
## ones with the given probability. Packets are released on session ticks
## (33 ms resolution at 30 Hz). Reliable packets are delayed but never dropped
## (ENet resends them) and keep their order. It only exists when an option is
## given, so normal sessions pay nothing.

var latency_ms: int
var jitter_ms: int
var loss_percent: float
var dropped: int = 0
var delayed: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _due: PackedFloat64Array = []
var _bytes: Array[PackedByteArray] = []
var _peers: PackedInt64Array = []
var _reliable: Array[bool] = []
var _last_reliable_due: float = 0.0


func _init(latency: int, jitter: int, loss: float, rng_seed: int = 0) -> void:
	latency_ms = latency
	jitter_ms = jitter
	loss_percent = loss
	_rng.seed = rng_seed if rng_seed != 0 else Time.get_ticks_usec()


func describe() -> String:
	return "latency %d ms, jitter %d ms, loss %.1f%%" % [latency_ms, jitter_ms, loss_percent]


func queue(bytes: PackedByteArray, peer_id: int, reliable: bool, now: float) -> void:
	if not reliable and _rng.randf() * 100.0 < loss_percent:
		dropped += 1
		return
	var due: float = now + (latency_ms + _rng.randf_range(-jitter_ms, jitter_ms)) / 1000.0
	if reliable:
		due = maxf(due, _last_reliable_due)
		_last_reliable_due = due
	_due.append(due)
	_bytes.append(bytes)
	_peers.append(peer_id)
	_reliable.append(reliable)
	delayed += 1


## Sends every packet that is due (unreliable ones may leave out of order).
func flush(session: NetSession, now: float) -> void:
	var i: int = 0
	while i < _due.size():
		if _due[i] <= now:
			session.transmit(_bytes[i], _peers[i], _reliable[i])
			_due.remove_at(i)
			_bytes.remove_at(i)
			_peers.remove_at(i)
			_reliable.remove_at(i)
		else:
			i += 1
