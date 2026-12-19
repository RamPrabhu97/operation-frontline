class_name NetLaunchOptions
extends RefCounted
## What to start: built by the main menu or parsed from the command line (user
## arguments after "--"):
##   --server | --host | --connect=IP[:PORT]   the mode (none: show the menu)
##   --port=N  --name=TEXT
##   --bot --script=ROUTE                      a bot client (tools/bot, test tool)
##   --seconds=N  --report=PATH                timed test runs and their report
##   --warmup=N                                timed runs: seconds before perf sampling (default: config)
##   --screenshot=PATH                         windowed test runs: PATH_1.png at half time, PATH_2.png at the end
##   --sim-latency=MS --sim-jitter=MS --sim-loss=PERCENT   (debug simulator)

var role: NetRole.Role = NetRole.Role.OFFLINE
var address: String = "127.0.0.1"
var port: int = 7777
var player_name: String = ""
## Non-empty: this client is a bot following this route (tools/bot).
var bot_route: String = ""
## > 0: quit after this many seconds (writing the report first).
var run_seconds: float = 0.0
var report_path: String = ""
## >= 0: overrides NetworkConfig.perf_warmup_seconds for this run.
var warmup_seconds: float = -1.0
var screenshot_path: String = ""
var sim_latency_ms: int = 0
var sim_jitter_ms: int = 0
var sim_loss_percent: float = 0.0
## Problems found while parsing (shown on the menu).
var errors: PackedStringArray = []


## Parses the user arguments; null when no network mode was requested.
static func from_args(args: PackedStringArray, default_port: int) -> NetLaunchOptions:
	var options: NetLaunchOptions = NetLaunchOptions.new()
	options.port = default_port
	var bot: bool = false
	for arg: String in args:
		var value: String = arg.get_slice("=", 1) if arg.contains("=") else ""
		match arg.get_slice("=", 0):
			"--server": options.role = NetRole.Role.SERVER
			"--host": options.role = NetRole.Role.HOST
			"--connect":
				options.role = NetRole.Role.CLIENT
				options.address = value.get_slice(":", 0)
				if value.contains(":"):
					options.port = _int_arg(options, "--connect port", value.get_slice(":", 1), 1, 65535)
			"--port": options.port = _int_arg(options, "--port", value, 1, 65535)
			"--name": options.player_name = value.left(NetMessages.MAX_NAME_BYTES)
			"--bot": bot = true
			"--script": options.bot_route = value
			"--seconds": options.run_seconds = maxf(value.to_float(), 0.0)
			"--report": options.report_path = value
			"--warmup": options.warmup_seconds = maxf(value.to_float(), 0.0)
			"--screenshot": options.screenshot_path = value
			"--sim-latency": options.sim_latency_ms = _int_arg(options, "--sim-latency", value, 0, 2000)
			"--sim-jitter": options.sim_jitter_ms = _int_arg(options, "--sim-jitter", value, 0, 1000)
			"--sim-loss": options.sim_loss_percent = clampf(value.to_float(), 0.0, 100.0)
	if options.role == NetRole.Role.OFFLINE:
		return null
	if bot and options.bot_route.is_empty():
		options.bot_route = "square"
	if not bot:
		options.bot_route = ""
	if options.role == NetRole.Role.CLIENT and options.address.is_empty():
		options.errors.append("--connect needs an address")
	return options


func wants_simulator() -> bool:
	return sim_latency_ms > 0 or sim_jitter_ms > 0 or sim_loss_percent > 0.0


static func _int_arg(options: NetLaunchOptions, label: String, text: String, low: int, high: int) -> int:
	if not text.is_valid_int() or text.to_int() < low or text.to_int() > high:
		options.errors.append("%s must be %d..%d (got '%s')" % [label, low, high, text])
		return clampi(text.to_int(), low, high)
	return text.to_int()
