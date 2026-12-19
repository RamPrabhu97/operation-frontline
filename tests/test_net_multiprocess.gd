extends "res://tests/test_case.gd"
## Phase 4B: real multi-process session on localhost. Starts a headless
## dedicated server and two headless bot clients (test tool) as OS processes;
## the bots walk scripted routes. Passes only if:
## - every intent the server applied as FRESH equals the bot's scripted intent
##   for that sequence (the server simulated what the client sent, in order);
## - replaying the server's applied intents in a reference simulation here
##   reproduces the server's final positions (server authority = Player.simulate);
## - each bot saw the other (from its report) where the server says it is, and
##   its own player shows the server's state.

const ProcessPriority = preload("res://tests/process_priority.gd")
const PORT: int = 27931
const ROUTES: Dictionary = {"BotA": "square", "BotB": "runner"}
const TOLERANCE: float = 0.001

var _tree: SceneTree
var _dir: String


func run(tree: SceneTree) -> void:
	_tree = tree
	await tree.process_frame
	_dir = OS.get_user_data_dir().path_join("net_multiprocess")
	DirAccess.make_dir_recursive_absolute(_dir)
	for file: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(file))
	var pids: Array[int] = [_spawn(["--server", "--port=%d" % PORT, "--seconds=17", "--report=" + _path("server")])]
	ProcessPriority.raise([pids[0]], [])
	await _frames(75) # let the server start listening
	for bot: String in ROUTES:
		pids.append(_spawn(["--bot", "--connect=127.0.0.1:%d" % PORT, "--script=" + ROUTES[bot],
				"--name=" + bot, "--seconds=12", "--report=" + _path(bot)]))
	ProcessPriority.raise([], pids.slice(1))
	for i: int in 30 * 45:
		if pids.all(func(pid: int) -> bool: return not OS.is_process_running(pid)):
			break
		await _tree.physics_frame
	check(pids.all(func(pid: int) -> bool: return not OS.is_process_running(pid)), "server and bots finished within 45 s")
	for pid: int in pids:
		if OS.is_process_running(pid):
			OS.kill(pid)
	var server: Dictionary = _read_server(_path("server"))
	var bots: Dictionary = {}
	for bot: String in ROUTES:
		bots[bot] = _read_bot(_path(bot))
	check(server.size() == 2 and bots.BotA.has("own") and bots.BotB.has("own"),
			"reports: server saw 2 players, both bots connected (server %d players)" % server.size())
	if server.size() != 2 or not bots.BotA.has("own") or not bots.BotB.has("own"):
		return
	for bot: String in ROUTES:
		var peer_id: int = bots[bot].own_id
		check(server.has(peer_id), "%s (peer %d) is known to the server" % [bot, peer_id])
		if server.has(peer_id):
			await _check_player(bot, ROUTES[bot], server[peer_id], bots[bot])
	var a: Dictionary = bots.BotA
	var b: Dictionary = bots.BotB
	check(a.seen.has(b.own_id) and b.seen.has(a.own_id), "each bot saw the other")
	if a.seen.has(b.own_id) and b.seen.has(a.own_id):
		var a_sees_b: float = (a.seen[b.own_id] as Vector3).distance_to(server[b.own_id].final)
		var b_sees_a: float = (b.seen[a.own_id] as Vector3).distance_to(server[a.own_id].final)
		check(a_sees_b < 0.25 and b_sees_a < 0.25,
				"each bot draws the other where the server has it (%.3f m, %.3f m)" % [a_sees_b, b_sees_a])


func _check_player(bot: String, route: String, record: Dictionary, report: Dictionary) -> void:
	var entries: PackedStringArray = record.intents
	var fresh_ok: bool = true
	var fresh: int = 0
	var packet: NetIntentCodec.IntentPacket = NetIntentCodec.IntentPacket.new()
	var expected: PlayerIntent = PlayerIntent.new()
	for entry: String in entries:
		var parts: PackedStringArray = entry.split(":")
		if parts[0].to_int() != NetInputBuffer.Pop.FRESH:
			continue
		fresh += 1
		NetIntentCodec.decode(parts[2].hex_decode(), packet, -2.0, 2.0)
		BotRoutes.fill(route, parts[1].to_int() - 1, expected)
		NetIntentCodec.quantize(expected, -2.0, 2.0)
		var got: PlayerIntent = packet.intents[0]
		fresh_ok = fresh_ok and got.move == expected.move and got.look_yaw == expected.look_yaw \
				and got.wants_run == expected.wants_run and got.wants_jump == expected.wants_jump \
				and got.wants_crouch == expected.wants_crouch and got.wants_aim == expected.wants_aim
	check(fresh > 200 and fresh_ok, "%s: all %d fresh intents the server applied equal the bot's script for their sequence" % [bot, fresh])
	var replayed: Vector3 = await _replay(record.slot, entries)
	check(replayed.distance_to(record.final) <= TOLERANCE,
			"%s: reference replay of the %d applied intents reproduces the server position (%s vs %s)" % [bot, entries.size(), replayed, record.final])
	check((report.own as Vector3).distance_to(record.final) < 0.01, "%s: the bot's own player shows the server state" % bot)
	print("      (%s: fresh %d, repeated %d, neutral %d, waiting %d)" % [bot, record.fresh, record.repeated, record.neutral, record.waiting])


## Reference simulation: the same spawn slot and the server's applied intents,
## through Player.simulate in the real level (several ticks per physics frame).
func _replay(slot: int, entries: PackedStringArray) -> Vector3:
	var main: GameManager = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	(main.get_node("MouseCapture") as MouseCaptureController).capture_on_start = false
	_tree.root.add_child(main)
	await _tree.physics_frame
	var player: Player = main.spawn_network_player(4242, slot, false, "Reference")
	player.set_physics_process(false)
	var packet: NetIntentCodec.IntentPacket = NetIntentCodec.IntentPacket.new()
	for i: int in entries.size():
		if i % 15 == 0:
			await _tree.physics_frame
		NetIntentCodec.decode(entries[i].split(":")[2].hex_decode(), packet, -2.0, 2.0)
		player.simulate(packet.intents[0], 1.0 / 30.0)
	var final: Vector3 = player.global_position
	main.queue_free()
	await _tree.physics_frame
	return final


func _spawn(args: Array) -> int:
	var all: PackedStringArray = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--"]
	all.append_array(args)
	return OS.create_process(OS.get_executable_path(), all)


func _path(label: String) -> String:
	return _dir.path_join(label + ".txt")


func _frames(count: int) -> void:
	for i: int in count:
		await _tree.physics_frame


## peer id -> {slot, final, fresh, repeated, neutral, waiting, intents}
func _read_server(path: String) -> Dictionary:
	var players: Dictionary = {}
	for line: String in FileAccess.get_file_as_string(path).split("\n", false):
		var f: PackedStringArray = line.split(" ")
		if f[0] == "player":
			players[f[1].to_int()] = {slot = f[3].to_int(), fresh = f[5].to_int(), repeated = f[7].to_int(),
					neutral = f[9].to_int(), waiting = f[11].to_int(),
					final = Vector3(f[13].to_float(), f[14].to_float(), f[15].to_float()), intents = PackedStringArray()}
		elif f[0] == "intents" and players.has(f[1].to_int()) and f.size() > 2:
			players[f[1].to_int()].intents = f[2].split(",")
	return players


## {own_id, own, seen: {peer id -> position}}
func _read_bot(path: String) -> Dictionary:
	var report: Dictionary = {seen = {}}
	for line: String in FileAccess.get_file_as_string(path).split("\n", false):
		var f: PackedStringArray = line.split(" ")
		if f[0] == "own":
			report.own_id = f[1].to_int()
			report.own = Vector3(f[2].to_float(), f[3].to_float(), f[4].to_float())
		elif f[0] == "seen":
			report.seen[f[1].to_int()] = Vector3(f[2].to_float(), f[3].to_float(), f[4].to_float())
	return report
