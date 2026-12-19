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
## Wall-clock gaps between session ticks. A stall (the OS gave the cores to
## something else) makes a process send and simulate in a burst afterwards.
var worst_tick_gap_ms: float = 0.0
var stalls: int = 0
## Time spent in networking code (session, packets, client prediction and
## interpolation) and the ticks it was spread over: its per-tick cost.
var work_usec: int = 0
var ticks: int = 0
var _last_tick_usec: int = 0

var _window: float = 0.0
var _time: float = 0.0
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


## Once per session tick; a gap above stall_ms counts as a stall.
func on_tick(stall_ms: float) -> void:
	var now: int = Time.get_ticks_usec()
	ticks += 1
	if _last_tick_usec > 0:
		var gap: float = (now - _last_tick_usec) / 1000.0
		worst_tick_gap_ms = maxf(worst_tick_gap_ms, gap)
		stalls += 1 if gap > stall_ms else 0
	_last_tick_usec = now


func add_work(usec: int) -> void:
	work_usec += usec


func advance(delta: float) -> void:
	_time += delta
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
	return "rtt=%.0fms snaps/s=%.1f in=%.1fKB/s out=%.1fKB/s corrections=%d invalid=%d limited=%d stalls=%d worst_gap=%.0fms net_work=%.3fms/tick in_avg=%.2fKB/s out_avg=%.2fKB/s" % [
		rtt_ms, snapshots_per_second, bytes_in_per_second / 1024.0, bytes_out_per_second / 1024.0,
		corrections, invalid_packets, rate_limited_packets, stalls, worst_tick_gap_ms,
		work_usec / 1000.0 / maxi(ticks, 1), bytes_in_total / 1024.0 / maxf(_time, 1.0), bytes_out_total / 1024.0 / maxf(_time, 1.0)]
