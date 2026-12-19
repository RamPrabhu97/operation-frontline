extends "res://tests/test_case.gd"
## Phase 4D: 100 joins and leaves against a real server game (the SERVER role
## of main.tscn, in process, real ENet on localhost). Each client completes the
## handshake, is spawned, sends intents for a few ticks and leaves. Passes only
## if every join spawned a player, every leave despawned it, and the engine's object, node and orphan-node
## counts do not grow (measured after a warm-up cycle).

const PORT: int = 27971
const CYCLES: int = 100
## Objects that may differ from the warm-up baseline (ENet/peer bookkeeping
## settles over a few cycles); growth per cycle would exceed this many times over.
const OBJECT_SLACK: int = 20

var _tree: SceneTree
var _game: GameManager


func run(tree: SceneTree) -> void:
	_tree = tree
	await tree.process_frame
	var launch: NetLaunchOptions = NetLaunchOptions.new()
	launch.role = NetRole.Role.SERVER
	launch.port = PORT
	_game = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	_game.launch = launch
	(_game.get_node("MouseCapture") as MouseCaptureController).capture_on_start = false
	tree.root.add_child(_game)
	await _frames(2)
	var simulation: ServerSimulation = _game.network.server_simulation
	var joined: int = 0
	var despawned: int = 0
	var baseline: PackedInt32Array = []
	for cycle: int in CYCLES:
		if await _cycle(cycle, simulation):
			joined += 1
		await _until(func() -> bool: return simulation.player_count() == 0)
		despawned += 1 if simulation.player_count() == 0 else 0
		if cycle == 4: # warm-up: first spawns load resources, ENet allocates its peer slots
			await _frames(3)
			baseline = _counts()
	await _frames(3)
	var final: PackedInt32Array = _counts()
	check(joined == CYCLES and despawned == CYCLES, "%d joins spawned a player and %d leaves despawned it (of %d)" % [joined, despawned, CYCLES])
	check(final[0] - baseline[0] <= OBJECT_SLACK and final[1] == baseline[1] and final[2] <= baseline[2],
			"no growth over %d cycles after warm-up: objects %d -> %d, nodes %d -> %d, orphan nodes %d -> %d" % [
				CYCLES - 5, baseline[0], final[0], baseline[1], final[1], baseline[2], final[2]])
	print("      (objects %d -> %d, nodes %d -> %d, orphan nodes %d -> %d)" % [baseline[0], final[0], baseline[1], final[1], baseline[2], final[2]])
	check(not _game.network.session.is_closed(), "server still running")
	_game.queue_free()
	await _frames(3)


## One client: join, a few intents, leave. True when the server spawned it.
func _cycle(cycle: int, simulation: ServerSimulation) -> bool:
	var session: NetSession = NetSession.new()
	session.name = "Churn%d" % cycle
	session.config = _game.network.session.config
	_tree.root.add_child(session)
	var state: Dictionary = {welcome = null}
	session.connected.connect(func(w: NetMessages.Welcome) -> void: state.welcome = w)
	session.join("127.0.0.1", PORT, "Churn")
	await _until(func() -> bool: return state.welcome != null)
	var spawned: bool = state.welcome != null and simulation.get_player(state.welcome.peer_id) != null
	var intent: PlayerIntent = PlayerIntent.new()
	intent.move = Vector2(0, -1)
	for seq: int in range(1, 6):
		session.send_to_server(NetIntentCodec.encode(seq, [intent], 1), false)
		await _tree.physics_frame
	session.close()
	session.queue_free()
	return spawned


## [objects, nodes, orphan nodes]
func _counts() -> PackedInt32Array:
	return [int(Performance.get_monitor(Performance.OBJECT_COUNT)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))]


func _until(condition: Callable, max_frames: int = 150) -> void:
	for i: int in max_frames:
		if condition.call():
			return
		await _tree.physics_frame


func _frames(count: int) -> void:
	for i: int in count:
		await _tree.physics_frame
