extends "res://tests/test_case.gd"
## Phase 4A: NetInputBuffer rules (start-up buffering, in-order, late,
## duplicate, missing -> repeat then neutral, rebuffer after starvation, burst,
## too far) and NetClock convergence on simulated RTT/jitter; NetRole and the
## network config.

const B = preload("res://scripts/networking/net_input_buffer.gd")


func run(_tree: SceneTree) -> void:
	_test_buffer()
	_test_clock()
	_test_role_and_config()


func _intent(seq: int) -> PlayerIntent:
	var intent: PlayerIntent = PlayerIntent.new()
	intent.move = Vector2(0, -1)
	intent.look_yaw = seq * 0.01 # identifies the sequence
	intent.wants_jump = true
	return intent


func _seq_of(intent: PlayerIntent) -> int:
	return roundi(intent.look_yaw / 0.01)


func _test_buffer() -> void:
	var buffer: NetInputBuffer = NetInputBuffer.new(2, 8, 3)
	var out: PlayerIntent = PlayerIntent.new()
	check(buffer.pop(out) == B.Pop.WAITING and out.move == Vector2.ZERO, "empty: waiting, neutral intent")
	buffer.push(1, _intent(1))
	check(buffer.pop(out) == B.Pop.WAITING, "one buffered (< 2): still waiting")
	buffer.push(2, _intent(2))
	check(buffer.pop(out) == B.Pop.FRESH and _seq_of(out) == 1 and buffer.ack == 1, "two buffered: starts at the oldest (seq 1)")
	check(buffer.push(1, _intent(1)) == B.Push.LATE and buffer.push(2, _intent(2)) == B.Push.DUPLICATE,
			"already consumed -> late; already buffered -> duplicate")
	buffer.push(3, _intent(3))
	buffer.push(4, _intent(4)) # redundancy: packet carries 4,3,2
	check(buffer.pop(out) == B.Pop.FRESH and _seq_of(out) == 2, "in order: seq 2")
	check(buffer.pop(out) == B.Pop.FRESH and _seq_of(out) == 3, "in order: seq 3")
	check(buffer.pop(out) == B.Pop.FRESH and _seq_of(out) == 4 and buffer.ack == 4, "in order: seq 4, ack 4")
	# Missing 5..: repeat the last (one-tick actions cleared) for 3 ticks, consuming 5, 6, 7.
	var repeats_ok: bool = true
	for k: int in 3:
		repeats_ok = repeats_ok and buffer.pop(out) == B.Pop.REPEATED and _seq_of(out) == 4 \
				and out.move == Vector2(0, -1) and not out.wants_jump
	check(repeats_ok and buffer.ack == 7, "missing: last intent repeated 3 ticks without jump, ack advances to 7")
	check(buffer.push(6, _intent(6)) == B.Push.LATE, "the real seq 6 arriving after its repeat is discarded")
	check(buffer.pop(out) == B.Pop.NEUTRAL and out.move == Vector2.ZERO and is_equal_approx(out.look_yaw, 0.04),
			"starved after 3 repeats: neutral (no move, look kept), ack held")
	check(buffer.ack == 7 and buffer.pop(out) == B.Pop.WAITING, "then waits to rebuffer")
	buffer.push(8, _intent(8))
	buffer.push(9, _intent(9))
	check(buffer.pop(out) == B.Pop.FRESH and _seq_of(out) == 8, "client resumes at 8: consumed normally")
	# Burst: 20 intents at once -> only 8 kept, the oldest dropped, latency bounded.
	for seq: int in range(10, 30):
		buffer.push(seq, _intent(seq))
	check(buffer.buffered == 8 and buffer.overflow_dropped == 13, "burst (1 + 20 buffered): capped at 8, 13 oldest dropped (%d)" % buffer.overflow_dropped)
	check(buffer.pop(out) == B.Pop.FRESH and _seq_of(out) == 22, "after the burst, consumption skips to the oldest kept (22)")
	check(buffer.push(22 + NetInputBuffer.WINDOW + 1, _intent(1)) == B.Push.TOO_FAR, "a sequence a full window ahead is rejected")
	var no_alloc: NetInputBuffer = NetInputBuffer.new(1, 8, 0)
	no_alloc.push(1, _intent(1))
	no_alloc.pop(out)
	check(no_alloc.pop(out) == B.Pop.NEUTRAL, "max_repeat 0: a missing intent goes straight to neutral")


## 200 pings with RTT 100 ms +/- 30 ms; the true server clock is 12.3 s ahead.
func _test_clock() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9
	var clock: NetClock = NetClock.new(30)
	var true_offset: float = 12.3
	var local: float = 100.0
	for i: int in 200:
		var rtt: float = 0.1 + rng.randf_range(-0.03, 0.03)
		var up: float = rtt * rng.randf_range(0.4, 0.6)
		var server_tick: int = floori((local + up + true_offset) * 30.0)
		clock.on_pong(local, server_tick, local + rtt)
		local += 0.5
	check(absf(clock.rtt - 0.1) < 0.015, "RTT converges to 100 ms (%.1f ms)" % (clock.rtt * 1000.0))
	check(clock.rtt_jitter > 0.005 and clock.rtt_jitter < 0.03, "RTT jitter estimated (%.1f ms)" % (clock.rtt_jitter * 1000.0))
	var tick_error: float = clock.server_tick_at(local) - (local + true_offset) * 30.0
	check(absf(tick_error) < 1.0, "server tick estimate within 1 tick (%.2f)" % tick_error)
	# Snapshot timeline: one per tick, arrival jitter +/- 30 ms around a 50 ms one-way delay.
	var start: float = local
	for t: int in 300:
		var arrival: float = start + t / 30.0 + 0.05 + rng.randf_range(-0.03, 0.03)
		clock.on_snapshot(t, arrival)
	var expected: float = (start + 299 / 30.0 + 0.05)
	var timeline_error: float = clock.timeline_tick(expected) - 299.0
	check(absf(timeline_error) < 0.5, "snapshot timeline converges to the mean arrival (error %.2f ticks)" % timeline_error)
	clock.on_snapshot(10000, expected)
	check(absf(clock.timeline_tick(expected) - 10000.0) < 0.01, "a large jump (> 0.25 s) resets the timeline")


func _test_role_and_config() -> void:
	var R: Dictionary = NetRole.Role
	check(NetRole.is_authority(R.SERVER) and NetRole.is_authority(R.HOST) and NetRole.is_authority(R.OFFLINE)
			and not NetRole.is_authority(R.CLIENT), "authority: offline, server, host")
	check(NetRole.has_local_player(R.CLIENT) and NetRole.has_local_player(R.HOST)
			and not NetRole.has_local_player(R.SERVER), "local player: offline, client, host (not a dedicated server)")
	check(not NetRole.is_networked(R.OFFLINE) and NetRole.is_networked(R.CLIENT), "networked: all but offline")
	var cfg: NetworkConfig = load("res://resources/configuration/network_config.tres")
	check(cfg != null and cfg.get_validation_errors().is_empty(), "network_config.tres is valid (%s)" % (cfg.get_validation_errors() if cfg else "missing"))
	check(cfg.default_port == 7777 and cfg.max_players == 20 and cfg.tick_rate == 30 and cfg.snapshot_divisor == 1
			and is_equal_approx(cfg.interpolation_delay_ticks / cfg.tick_rate, 0.1) and cfg.input_buffer_ticks == 2,
			"planned defaults: port 7777, 20 players, 30 Hz ticks and snapshots, 100 ms interpolation, 2-tick buffer")
	var bad: NetworkConfig = NetworkConfig.new()
	bad.tick_rate = 60
	check(not bad.get_validation_errors().is_empty(), "a tick rate different from physics is reported")
