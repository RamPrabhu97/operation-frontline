class_name NetworkIntentSource
extends IntentSource
## On the server: a remote player's intent for this tick comes from its
## NetInputBuffer (exactly one per tick). Optionally keeps a trace of every
## applied intent (test runs: the multi-process test replays it).

var buffer: NetInputBuffer
var last_status: NetInputBuffer.Pop = NetInputBuffer.Pop.WAITING
## Counts per NetInputBuffer.Pop value.
var pops: PackedInt32Array = [0, 0, 0, 0]
## When enabled, one entry per tick: "<Pop status>:<acked sequence>:<intent as a
## 1-intent IntentPacket in hex>".
var trace: PackedStringArray = []
var tracing: bool = false

var _trace_list: Array[PlayerIntent] = [null]


func _init(input_buffer: NetInputBuffer) -> void:
	buffer = input_buffer


func fill_intent(intent: PlayerIntent) -> void:
	last_status = buffer.pop(intent)
	pops[last_status] += 1
	if tracing:
		_trace_list[0] = intent
		trace.append("%d:%d:%s" % [last_status, buffer.ack, NetIntentCodec.encode(1, _trace_list, 1).hex_encode()])
