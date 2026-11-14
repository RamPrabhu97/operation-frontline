extends SceneTree
## Windowed run + performance probe (not part of run_all).
##   godot --path . --script res://tests/perf_probe.gd -- --seconds=130
## Loads the real main scene, drives the player around with scripted intents
## (run/walk/crouch/aim/jump, camera sweeping), samples Performance monitors
## every 5 s, then prints a summary and any engine errors/warnings.
## The mouse is NOT captured, so the probe does not grab the user's cursor.
## Add `--uncapped` to measure headroom: sets max_fps 0 and vsync off at runtime
## only (project.godot is never modified).

const ScriptedIntentSource = preload("res://tests/scripted_intent_source.gd")
const SAMPLE_INTERVAL: float = 5.0
## Frame-time stats ignore the first seconds (load and shader warm-up).
const STATS_WARMUP: float = 5.0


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
	_probe()


func _probe() -> void:
	var seconds: float = 130.0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			seconds = arg.trim_prefix("--seconds=").to_float()
		elif arg == "--uncapped":
			Engine.max_fps = 0
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var counter: ErrorCounter = ErrorCounter.new()
	OS.add_logger(counter)

	var main: GameManager = (load("res://scenes/main/main.tscn") as PackedScene).instantiate() as GameManager
	(main.get_node("MouseCapture") as MouseCaptureController).capture_on_start = false
	root.add_child(main)
	await physics_frame
	var player: Player = main.local_player
	var look: LookInput = player.get_node("LocalControl/LookInput") as LookInput
	var source: IntentSource = ScriptedIntentSource.new()
	player.add_child(source)
	player.set_intent_source(source)
	var next: PlayerIntent = source.get("next")

	var fps_samples: PackedFloat32Array = []
	var max_draw_calls: int = 0
	var max_static_mb: float = 0.0
	var frames: int = 0
	var frame_ms_total: float = 0.0
	var frame_ms_max: float = 0.0
	var physics_ms_total: float = 0.0
	var physics_ms_max: float = 0.0
	var elapsed: float = 0.0
	var since_sample: float = 0.0
	var start_msec: int = Time.get_ticks_msec()
	while elapsed < seconds:
		await process_frame
		var now: float = (Time.get_ticks_msec() - start_msec) / 1000.0
		var frame_ms: float = (now - elapsed) * 1000.0
		since_sample += now - elapsed
		if elapsed >= STATS_WARMUP:
			frames += 1
			frame_ms_total += frame_ms
			frame_ms_max = maxf(frame_ms_max, frame_ms)
			var physics_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			physics_ms_total += physics_ms
			physics_ms_max = maxf(physics_ms_max, physics_ms)
		elapsed = now
		# Scripted behaviour cycling every 12 s.
		var phase: float = fmod(elapsed, 12.0)
		look.yaw = wrapf(elapsed * 0.35, -PI, PI)
		next.look_yaw = look.yaw
		next.move = Vector2(0, -1) if phase < 9.0 else Vector2.ZERO
		next.wants_run = phase < 3.0
		next.wants_crouch = phase >= 6.0 and phase < 8.0
		next.wants_aim = phase >= 3.0 and phase < 6.0
		if phase >= 9.0 and phase < 9.1:
			next.wants_jump = true
		var draw_calls: int = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		max_draw_calls = maxi(max_draw_calls, draw_calls)
		if since_sample >= SAMPLE_INTERVAL:
			since_sample = 0.0
			var fps: float = Performance.get_monitor(Performance.TIME_FPS)
			var static_mb: float = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
			fps_samples.append(fps)
			max_static_mb = maxf(max_static_mb, static_mb)
			print("t=%5.1fs fps=%4.1f draw_calls=%d objects=%d static_mem=%.1fMB state=%s" % [
				elapsed, fps, draw_calls, int(Performance.get_monitor(Performance.OBJECT_COUNT)),
				static_mb, LocomotionState.display_name(player.get_locomotion_state())])

	var total: float = 0.0
	var min_fps: float = INF
	for f: float in fps_samples:
		total += f
		min_fps = minf(min_fps, f)
	print("SUMMARY seconds=%.0f avg_fps=%.1f min_fps=%.1f max_draw_calls=%d max_static_mem=%.1fMB errors=%d warnings=%d" % [
		elapsed, total / maxf(fps_samples.size(), 1), min_fps, max_draw_calls, max_static_mb,
		counter.errors, counter.warnings])
	var n: float = maxf(frames, 1)
	print("FRAMES after %.0fs warm-up: count=%d avg_fps=%.1f avg_frame=%.2fms worst_frame=%.2fms avg_physics=%.2fms max_physics=%.2fms max_fps_setting=%d vsync=%d" % [
		STATS_WARMUP, frames, frames / maxf(elapsed - STATS_WARMUP, 0.001), frame_ms_total / n, frame_ms_max,
		physics_ms_total / n, physics_ms_max, Engine.max_fps, DisplayServer.window_get_vsync_mode()])
	OS.remove_logger(counter)
	quit(0 if counter.errors == 0 and counter.warnings == 0 else 1)
