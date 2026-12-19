class_name NetPerfSampler
extends RefCounted
## Timed network runs only (--seconds, used by load tests and windowed checks):
## per physics tick, samples the engine's physics-step time (every player's
## Player.simulate plus the physics server: the server's tick cost), FPS, draw
## calls, static memory and object count. The first `warmup` seconds (level
## load, joins) are skipped. One report line; nothing is allocated per tick.

var ticks: int = 0
var physics_ms_total: float = 0.0
var physics_ms_worst: float = 0.0
## Ticks whose physics step took longer than the tick budget.
var overruns: int = 0
var fps_min: float = INF
var fps_total: float = 0.0
var draw_calls_max: int = 0
var static_mb_max: float = 0.0
var objects_first: int = -1
var objects_last: int = 0

var _budget_ms: float
var _warmup: float
var _elapsed: float = 0.0


func _init(tick_rate: int, warmup: float) -> void:
	_budget_ms = 1000.0 / tick_rate
	_warmup = warmup


func sample(delta: float) -> void:
	_elapsed += delta
	if _elapsed < _warmup:
		return
	ticks += 1
	var physics_ms: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	physics_ms_total += physics_ms
	physics_ms_worst = maxf(physics_ms_worst, physics_ms)
	overruns += 1 if physics_ms > _budget_ms else 0
	var fps: float = Performance.get_monitor(Performance.TIME_FPS)
	fps_min = minf(fps_min, fps)
	fps_total += fps
	draw_calls_max = maxi(draw_calls_max, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	static_mb_max = maxf(static_mb_max, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0)
	objects_last = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	if objects_first < 0:
		objects_first = objects_last


func report_line() -> String:
	var n: int = maxi(ticks, 1)
	return "perf ticks=%d physics_avg=%.2fms physics_worst=%.2fms overruns=%d fps_avg=%.1f fps_min=%.1f draw_calls_max=%d static_max=%.1fMB objects_first=%d objects_last=%d" % [
		ticks, physics_ms_total / n, physics_ms_worst, overruns, fps_total / n, fps_min if ticks > 0 else 0.0,
		draw_calls_max, static_mb_max, objects_first, objects_last]
