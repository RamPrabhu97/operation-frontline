class_name NetStats
extends RefCounted
## Network counters for the debug overlay, bot reports and load tests. Rates
## are recomputed once per second of session time (advance()).

var rtt_ms: float = 0.0
var snapshots_per_second: float = 0.0
var bytes_in_per_second: float = 0.0
var bytes_out_per_second: float = 0.0
var corrections: int = 0
var invalid_packets: int = 0
var rate_limited_packets: int = 0
var snapshots_total: int = 0
var bytes_in_total: int = 0
var bytes_out_total: int = 0
var simulated_drops: int = 0

var _window: float = 0.0
var _snapshots_window: int = 0
var _in_window: int = 0
var _out_window: int = 0


func on_received(byte_count: int) -> void:
	bytes_in_total += byte_count
	_in_window += byte_count


func on_sent(byte_count: int) -> void:
	bytes_out_total += byte_count
	_out_window += byte_count


func on_snapshot() -> void:
	snapshots_total += 1
	_snapshots_window += 1


func advance(delta: float) -> void:
	_window += delta
	if _window < 1.0:
		return
	snapshots_per_second = _snapshots_window / _window
	bytes_in_per_second = _in_window / _window
	bytes_out_per_second = _out_window / _window
	_window = 0.0
	_snapshots_window = 0
	_in_window = 0
	_out_window = 0


func summary() -> String:
	return "rtt=%.0fms snaps/s=%.1f in=%.1fKB/s out=%.1fKB/s corrections=%d invalid=%d limited=%d" % [
		rtt_ms, snapshots_per_second, bytes_in_per_second / 1024.0, bytes_out_per_second / 1024.0,
		corrections, invalid_packets, rate_limited_packets]
