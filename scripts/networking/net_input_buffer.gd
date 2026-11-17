class_name NetInputBuffer
extends RefCounted
## The server's intent buffer for one peer (architecture §13.3). Pure and
## allocation-free per tick: a preallocated ring indexed by sequence number.
## push() files received intents; pop() yields exactly one intent per server tick.

enum Push { ACCEPTED, DUPLICATE, LATE, TOO_FAR }
enum Pop { FRESH, REPEATED, NEUTRAL, WAITING }

## Ring size, and how far ahead of the next expected sequence an intent may be.
const WINDOW: int = 64

## Last sequence consumed (or repeated / skipped): sent back as the ack.
var ack: int = 0
var buffered: int = 0
var duplicates: int = 0
var late: int = 0
var too_far: int = 0
var overflow_dropped: int = 0
var repeated: int = 0
var neutral: int = 0

var _buffer_ticks: int
var _max_buffered: int
var _max_repeat: int
var _seqs: PackedInt64Array = []
var _intents: Array[PlayerIntent] = []
var _last: PlayerIntent = PlayerIntent.new()
var _has_last: bool = false
var _started: bool = false
var _expected: int = 0
var _repeats: int = 0


func _init(buffer_ticks: int, max_buffered: int, max_repeat: int) -> void:
	_buffer_ticks = buffer_ticks
	_max_buffered = max_buffered
	_max_repeat = max_repeat
	_seqs.resize(WINDOW)
	_seqs.fill(0)
	for i: int in WINDOW:
		_intents.append(PlayerIntent.new())


func push(seq: int, intent: PlayerIntent) -> Push:
	if seq <= ack:
		late += 1
		return Push.LATE
	var floor_seq: int = maxi(ack + 1, _expected)
	if seq >= floor_seq + WINDOW:
		too_far += 1
		return Push.TOO_FAR
	var slot: int = seq % WINDOW
	if _seqs[slot] == seq:
		duplicates += 1
		return Push.DUPLICATE
	if _seqs[slot] != 0:
		buffered -= 1 # a stale entry from a skipped range
	_seqs[slot] = seq
	_intents[slot].copy_from(intent)
	buffered += 1
	while buffered > _max_buffered:
		_drop_oldest()
	return Push.ACCEPTED


## Fills `out` with this tick's intent and says where it came from.
func pop(out: PlayerIntent) -> Pop:
	if not _started:
		if buffered < _buffer_ticks:
			_neutral(out)
			return Pop.WAITING
		_started = true
		_expected = _oldest_seq()
		_repeats = 0
	var slot: int = _expected % WINDOW
	if _seqs[slot] == _expected:
		out.copy_from(_intents[slot])
		_seqs[slot] = 0
		buffered -= 1
		_last.copy_from(out)
		_has_last = true
		_advance()
		_repeats = 0
		return Pop.FRESH
	if _has_last and _repeats < _max_repeat:
		out.copy_from(_last)
		out.wants_jump = false
		out.wants_reload = false
		out.requested_weapon_slot = -1
		_advance()
		_repeats += 1
		repeated += 1
		return Pop.REPEATED
	# Starved: hold position and buffer up again before resuming.
	_started = false
	_neutral(out)
	neutral += 1
	return Pop.NEUTRAL


func _advance() -> void:
	ack = _expected
	_expected += 1


## No movement or actions; the last look direction is kept.
func _neutral(out: PlayerIntent) -> void:
	if _has_last:
		out.copy_from(_last)
	out.clear_actions()


func _oldest_seq() -> int:
	var oldest: int = 0
	for seq: int in _seqs:
		if seq != 0 and (oldest == 0 or seq < oldest):
			oldest = seq
	return oldest


func _drop_oldest() -> void:
	var oldest: int = _oldest_seq()
	_seqs[oldest % WINDOW] = 0
	buffered -= 1
	overflow_dropped += 1
	if _started and oldest >= _expected:
		ack = oldest
		_expected = oldest + 1
