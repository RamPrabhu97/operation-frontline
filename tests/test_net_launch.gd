extends "res://tests/test_case.gd"
## Phase 4B: command-line modes (NetLaunchOptions) and the main menu scene
## (controls present, defaults, offline path untouched).


func run(tree: SceneTree) -> void:
	check(NetLaunchOptions.from_args([], 7777) == null, "no network option: the menu is shown")
	var server: NetLaunchOptions = NetLaunchOptions.from_args(["--server", "--port=8000"], 7777)
	check(server != null and server.role == NetRole.Role.SERVER and server.port == 8000 and server.errors.is_empty(), "--server --port=8000")
	var host: NetLaunchOptions = NetLaunchOptions.from_args(["--host", "--name=Alice"], 7777)
	check(host.role == NetRole.Role.HOST and host.port == 7777 and host.player_name == "Alice", "--host uses the default port")
	var join: NetLaunchOptions = NetLaunchOptions.from_args(["--connect=192.168.1.20:7800"], 7777)
	check(join.role == NetRole.Role.CLIENT and join.address == "192.168.1.20" and join.port == 7800 and join.bot_route == "", "--connect=IP:PORT")
	var bot: NetLaunchOptions = NetLaunchOptions.from_args(["--bot", "--connect=127.0.0.1", "--script=runner", "--seconds=12",
			"--report=r.txt", "--sim-latency=100", "--sim-jitter=30", "--sim-loss=5"], 7777)
	check(bot.bot_route == "runner" and bot.run_seconds == 12.0 and bot.report_path == "r.txt" and bot.wants_simulator()
			and bot.sim_latency_ms == 100 and bot.sim_jitter_ms == 30 and is_equal_approx(bot.sim_loss_percent, 5.0),
			"bot options and simulator options")
	check(NetLaunchOptions.from_args(["--connect=1.2.3.4", "--script=runner"], 7777).bot_route == "", "--script without --bot is ignored")
	var bad: NetLaunchOptions = NetLaunchOptions.from_args(["--connect=1.2.3.4:99999"], 7777)
	check(not bad.errors.is_empty(), "an out-of-range port is reported")
	check(BotRoutes.is_known("square") and BotRoutes.is_known("mixed") and not BotRoutes.is_known("nope"), "bot routes")

	var menu: Control = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate() as Control
	tree.root.add_child(menu)
	await tree.process_frame
	check(menu.get_node("%HostButton") is Button and menu.get_node("%JoinButton") is Button
			and menu.get_node("%OfflineButton") is Button, "menu has Host, Join and Play Offline")
	check((menu.get_node("%PortEdit") as LineEdit).text == "7777" and (menu.get_node("%AddressEdit") as LineEdit).text == "127.0.0.1",
			"menu defaults: port 7777, address 127.0.0.1")
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/ui/main_menu.tscn", "the game starts at the menu")
	menu.queue_free()
	await tree.process_frame
