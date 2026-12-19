class_name NetworkGame
extends Node
## Network-session bootstrap under GameManager: creates the NetSession and the
## server side (ServerSimulation) or client side (NetClient), shows the network
## note on the HUD, returns to the menu with a message when the session ends,
## and handles timed test runs (--seconds, --report).

const MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const CONFIG_PATH: String = "res://resources/configuration/network_config.tres"
const CAMERA_CONFIG_PATH: String = "res://resources/configuration/camera_config.tres"

## Shown on the main menu after returning (set before the scene change).
static var menu_message: String = ""

var session: NetSession
var server_simulation: ServerSimulation
var client: NetClient
var launch: NetLaunchOptions

var _game: GameManager
var _elapsed: float = 0.0
var _shots_taken: int = 0
var _perf: NetPerfSampler


func start(game: GameManager, options: NetLaunchOptions) -> void:
	_game = game
	launch = options
	var config: NetworkConfig = load(CONFIG_PATH)
	var camera_config: CameraConfig = load(CAMERA_CONFIG_PATH)
	session = NetSession.new()
	session.name = "Session"
	session.config = config
	add_child(session)
	session.disconnected.connect(_end)
	if options.wants_simulator():
		session.simulator = NetworkConditionSimulator.new(options.sim_latency_ms, options.sim_jitter_ms,
				options.sim_loss_percent)
		print("[net] DEBUG network condition simulator on outgoing packets: %s" % session.simulator.describe())
	var error: Error
	if NetRole.is_authority(options.role):
		server_simulation = ServerSimulation.new()
		server_simulation.name = "ServerSimulation"
		add_child(server_simulation)
		server_simulation.setup(session, game, camera_config, not options.report_path.is_empty())
		session.spawn_provider = game.spawn_point_for_slot
		var local_name: String = "" if options.role == NetRole.Role.SERVER else _name_or("Host")
		error = session.host(options.port, local_name)
	else:
		client = NetClient.new()
		client.name = "NetClient"
		add_child(client)
		var bot: IntentSource = BotIntentSource.new(options.bot_route) if not options.bot_route.is_empty() else null
		client.setup(session, game, camera_config, bot)
		error = session.join(options.address, options.port, _name_or("Bot" if bot != null else "Player"))
	if error != OK:
		_end("Could not start the network session on port %d (%s)." % [options.port, error_string(error)])
		return
	print("[net] %s started (port %d)" % [NetRole.display_name(session.role), options.port])
	game.on_network_started(session)
	if options.run_seconds > 0.0:
		_perf = NetPerfSampler.new(config.tick_rate,
				options.warmup_seconds if options.warmup_seconds >= 0.0 else config.perf_warmup_seconds)
	set_physics_process(options.run_seconds > 0.0)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_perf.sample(delta)
	if not launch.screenshot_path.is_empty() and _elapsed >= launch.run_seconds * (_shots_taken + 1) / 2.0:
		_shots_taken += 1
		get_viewport().get_texture().get_image().save_png("%s_%d.png" % [launch.screenshot_path, _shots_taken])
	if _elapsed >= launch.run_seconds:
		set_physics_process(false)
		_write_report()
		session.close()
		get_tree().quit(0)


func _write_report() -> void:
	if launch.report_path.is_empty():
		return
	var lines: PackedStringArray = server_simulation.report() if server_simulation != null else client.report()
	if _perf != null:
		lines.append(_perf.report_line())
	var file: FileAccess = FileAccess.open(launch.report_path, FileAccess.WRITE)
	if file == null:
		push_error("NetworkGame: cannot write report %s" % launch.report_path)
		return
	file.store_string("\n".join(lines) + "\n")


## The session ended (rejected, lost, failed to start): back to the menu with
## the reason, or for headless test runs, report and quit with an error code.
func _end(reason: String) -> void:
	print("[net] session ended: %s" % reason)
	if launch.run_seconds > 0.0 or DisplayServer.get_name() == "headless":
		_write_report()
		get_tree().quit(2)
		return
	menu_message = reason
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)


func _name_or(fallback: String) -> String:
	return launch.player_name if not launch.player_name.is_empty() else fallback
