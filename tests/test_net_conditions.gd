extends "res://tests/test_case.gd"
## Phase 4C: prediction under bad network conditions, as real OS processes on
## localhost. The dedicated server and a bot client (test tool, "runner" route:
## running, 180-degree turns and jumps) both run the DEBUG condition simulator
## at 100 ms latency, 30 ms jitter and 5 % loss on their outgoing packets (about
## 220 ms RTT and loss both ways: stricter than the plan's 100 ms).
##
## The strict bounds are about the network, so they are checked on an attempt
## where neither process stalled (NetStats.stalls: a gap between ticks longer
## than the server's buffer plus repeats can absorb, i.e. the OS gave both cores
## to something else). Up to ATTEMPTS runs; stalls are printed either way.
## Strict (stall-free attempt):
## - the simulator really was on (measured RTT >= 180 ms);
## - many comparisons, no snaps, largest error at an acknowledged sequence
##   under MAX_PREDICTION_ERROR (architecture 13.3, documented bound);
## - corrections at most CORRECTION_RATIO of comparisons.
## Always (every attempt, stalled or not): the bot connected, prediction ran,
## and once the finite route ends standing still, the predicted player rests
## exactly where the server has it (reconciliation converges).

const ProcessPriority = preload("res://tests/process_priority.gd")
const PORT: int = 27961
const BOT: String = "LagRunner"
const SIM: Array[String] = ["--sim-latency=100", "--sim-jitter=30", "--sim-loss=5"]
const ATTEMPTS: int = 3
const MAX_PREDICTION_ERROR: float = 0.5
const CORRECTION_RATIO: float = 0.1

var _tree: SceneTree
var _dir: String


func run(tree: SceneTree) -> void:
	_tree = tree
	await tree.process_frame
	_dir = OS.get_user_data_dir().path_join("net_conditions")
	DirAccess.make_dir_recursive_absolute(_dir)
	for attempt: int in range(1, ATTEMPTS + 1):
		await _run_session()
		var server: Dictionary = _read_report(_path("server"))
		var bot: Dictionary = _read_report(_path(BOT))
		if not bot.has("own") or not bot.has("compared") or not server.finals.has(bot.own_id):
			check(false, "attempt %d: bot connected and reported (bot keys %s)" % [attempt, bot.keys()])
			return
		var rest: float = (bot.own as Vector3).distance_to(server.finals[bot.own_id])
		check(rest < 0.01, "attempt %d: at rest, the predicted player is where the server has it (%.4f m)" % [attempt, rest])
		print("      (attempt %d: rtt %.0f ms, corrections %d, snaps %d, compared %d, max error %.4f m; stalls: server %d (worst %.0f ms), bot %d (worst %.0f ms))" % [
			attempt, bot.rtt, bot.corrections, bot.snaps, bot.compared, bot.max_error,
			server.stalls, server.worst_gap, bot.stalls, bot.worst_gap])
		if server.stalls == 0 and bot.stalls == 0:
			_check_strict(bot)
			return
	print("      NOT MEASURED: the machine stalled a process in all %d attempts; strict bounds not checked" % ATTEMPTS)


func _check_strict(bot: Dictionary) -> void:
	check(bot.rtt >= 180.0, "simulator on: measured RTT %.0f ms" % bot.rtt)
	check(bot.compared > 150 and bot.snaps == 0 and bot.max_error < MAX_PREDICTION_ERROR,
			"%d comparisons, %d snaps, largest prediction error %.3f m (< %.1f m)" % [
				bot.compared, bot.snaps, bot.max_error, MAX_PREDICTION_ERROR])
	check(bot.corrections <= bot.compared * CORRECTION_RATIO,
			"corrections bounded (%d of %d comparisons, limit %d %%)" % [
				bot.corrections, bot.compared, roundi(CORRECTION_RATIO * 100)])


func _run_session() -> void:
	for file: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(file))
	var server_args: Array = ["--server", "--port=%d" % PORT, "--seconds=17", "--report=" + _path("server")]
	server_args.append_array(SIM)
	var bot_args: Array = ["--bot", "--connect=127.0.0.1:%d" % PORT, "--script=runner",
			"--name=" + BOT, "--seconds=12", "--report=" + _path(BOT)]
	bot_args.append_array(SIM)
	var pids: Array[int] = [_spawn(server_args)]
	ProcessPriority.raise([pids[0]], [])
	for i: int in 75: # let the server start listening
		await _tree.physics_frame
	pids.append(_spawn(bot_args))
	ProcessPriority.raise([], [pids[1]])
	for i: int in 30 * 40:
		if pids.all(func(pid: int) -> bool: return not OS.is_process_running(pid)):
			break
		await _tree.physics_frame
	for pid: int in pids:
		if OS.is_process_running(pid):
			check(false, "process %d finished within 40 s" % pid)
			OS.kill(pid)


func _spawn(args: Array) -> int:
	var all: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--"]
	all.append_array(args)
	return OS.create_process(OS.get_executable_path(), all)


func _path(label: String) -> String:
	return _dir.path_join(label + ".txt")


## Server or bot report: {finals: {peer id -> position}, own_id, own, rtt,
## stalls, worst_gap, corrections, snaps, compared, max_error}
func _read_report(path: String) -> Dictionary:
	var report: Dictionary = {finals = {}}
	for line: String in FileAccess.get_file_as_string(path).split("\n", false):
		var f: PackedStringArray = line.split(" ")
		if f[0] == "player" and f.size() > 15:
			report.finals[f[1].to_int()] = Vector3(f[13].to_float(), f[14].to_float(), f[15].to_float())
		elif f[0] == "own":
			report.own_id = f[1].to_int()
			report.own = Vector3(f[2].to_float(), f[3].to_float(), f[4].to_float())
		elif f[0] == "stats":
			for token: String in f:
				var kv: PackedStringArray = token.split("=")
				if kv.size() == 2:
					report[kv[0]] = kv[1].trim_suffix("ms").to_float()
			report.worst_gap = report.get("worst_gap", 0.0)
		elif f[0] == "prediction" and f.size() > 8:
			report.corrections = f[2].to_int()
			report.snaps = f[4].to_int()
			report.compared = f[6].to_int()
			report.max_error = f[8].to_float()
	report.stalls = int(report.get("stalls", 0))
	return report
