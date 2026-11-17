class_name NetClock
extends RefCounted
## Client clock estimates (architecture §13.3). Pure: callers pass local times
## in seconds. RTT and the server-tick offset come from Ping/Pong; the snapshot
## timeline (for remote-player interpolation) follows snapshot arrivals. All
## are smoothed with exponential moving averages.

const RTT_ALPHA: float = 0.125
const OFFSET_ALPHA: float = 0.1
const TIMELINE_ALPHA: float = 0.05
## The timeline jumps instead of drifting when it is off by more than this (s).
const TIMELINE_RESET: float = 0.25

## Smoothed round-trip time and its mean deviation (s).
var rtt: float = 0.0
var rtt_jitter: float = 0.0
var has_sync: bool = false

var _tick_rate: float
## server_time - local_time (s), where server_time = server_tick / tick_rate.
var _server_offset: float = 0.0
var _timeline_offset: float = 0.0
var _has_timeline: bool = false


func _init(tick_rate: int) -> void:
	_tick_rate = float(tick_rate)


## A Pong for a Ping sent at sent_s arrived at received_s carrying server_tick.
func on_pong(sent_s: float, server_tick: int, received_s: float) -> void:
	var sample: float = received_s - sent_s
	if sample < 0.0:
		return
	# The server stamped the tick about half a round trip before we received it.
	var offset: float = server_tick / _tick_rate + sample * 0.5 - received_s
	if not has_sync:
		rtt = sample
		_server_offset = offset
		has_sync = true
		return
	rtt_jitter += (absf(sample - rtt) - rtt_jitter) * RTT_ALPHA
	rtt += (sample - rtt) * RTT_ALPHA
	_server_offset += (offset - _server_offset) * OFFSET_ALPHA


## Estimated current server tick (fractional).
func server_tick_at(local_s: float) -> float:
	return (local_s + _server_offset) * _tick_rate


## A snapshot for server_tick arrived at local_s.
func on_snapshot(server_tick: int, local_s: float) -> void:
	var offset: float = server_tick / _tick_rate - local_s
	if not _has_timeline or absf(offset - _timeline_offset) > TIMELINE_RESET:
		_timeline_offset = offset
		_has_timeline = true
	else:
		_timeline_offset += (offset - _timeline_offset) * TIMELINE_ALPHA


func has_timeline() -> bool:
	return _has_timeline


## The smoothed tick of snapshots arriving now (fractional); remote players are
## drawn interpolation_delay ticks behind this.
func timeline_tick(local_s: float) -> float:
	return (local_s + _timeline_offset) * _tick_rate
