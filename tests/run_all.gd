extends SceneTree
## Entry point: godot --headless --path . --script res://tests/run_all.gd
## Prints PASS/FAIL per test, fails on any engine error or warning, and exits
## non-zero on failure. Add `-- --only=<substring>` to run only matching test files.

const TESTS: Array[String] = [
	"res://tests/test_configs.gd",
	"res://tests/test_state_resolver.gd",
	"res://tests/test_movement_math.gd",
	"res://tests/test_crouch_input.gd",
	"res://tests/test_weapon_rules.gd",
	"res://tests/test_auto_reload.gd",
	"res://tests/test_health.gd",
	"res://tests/test_spread.gd",
	"res://tests/test_look_and_camera.gd",
	"res://tests/test_smoke.gd",
	"res://tests/test_step_up.gd",
	"res://tests/test_shots.gd",
	"res://tests/test_presentation.gd",
	"res://tests/test_weapon_visual.gd",
	"res://tests/test_damage.gd",
	"res://tests/test_respawn.gd",
	"res://tests/test_respawn_input.gd",
	"res://tests/test_kill_feed.gd",
	"res://tests/test_net_sim_state.gd",
	"res://tests/test_net_messages.gd",
	"res://tests/test_net_snapshot.gd",
	"res://tests/test_net_buffer_clock.gd",
	"res://tests/test_net_session.gd",
	"res://tests/test_net_multiprocess.gd",
	"res://tests/test_net_server_abuse.gd",
	"res://tests/test_net_launch.gd",
	"res://tests/test_net_prediction.gd",
	"res://tests/test_net_conditions.gd",
	"res://tests/test_net_churn.gd",
]


class ErrorCounter extends Logger:
	var errors: int = 0
	var warnings: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_rationale: String, _editor_notify: bool, error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			warnings += 1
		else:
			errors += 1

	func _log_message(_message: String, is_error: bool) -> void:
		if is_error:
			errors += 1


func _initialize() -> void:
	_run_all()


func _run_all() -> void:
	var counter: ErrorCounter = ErrorCounter.new()
	OS.add_logger(counter)
	var failed: int = 0
	var only: String = ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	var total: int = 0
	for path: String in TESTS:
		if not only.is_empty() and not path.contains(only):
			continue
		total += 1
		var script: GDScript = load(path) as GDScript
		if script == null or not script.can_instantiate():
			failed += 1
			print("FAIL  %s (script failed to load)" % path.get_file())
			continue
		var test: RefCounted = script.new()
		await test.run(self)
		var failures: PackedStringArray = test.get("failures")
		if failures.is_empty():
			print("PASS  %s (%d checks)" % [path.get_file(), test.get("checks")])
		else:
			failed += 1
			print("FAIL  %s" % path.get_file())
			for failure: String in failures:
				print("      - ", failure)
	OS.remove_logger(counter)
	if counter.errors > 0 or counter.warnings > 0:
		failed += 1
		print("FAIL  engine reported %d error(s) and %d warning(s) during the run" % [counter.errors, counter.warnings])
	print("%s: %d of %d test files failed" % ["FAILED" if failed > 0 else "ALL PASSED", failed, total])
	quit(1 if failed > 0 else 0)
