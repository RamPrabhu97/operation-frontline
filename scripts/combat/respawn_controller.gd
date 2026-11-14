class_name RespawnController
extends RefCounted
## Simulation-timed respawns. A tracked Damageable that is eliminated waits
## respawn_delay of simulation time (advanced by step(delta) from the physics
## tick), then its respawn callable runs. No Timer nodes, no wall clock: 3.0 s
## at 30 Hz is exactly 90 ticks.

signal respawn_scheduled(damageable: Damageable)

## Float tolerance so a delay that lands on a tick boundary fires on that tick.
const EPSILON: float = 0.0001

var _delay: float
## Damageable -> Callable that brings it back.
var _respawners: Dictionary = {}
## Damageable -> remaining simulation seconds.
var _pending: Dictionary = {}


func _init(respawn_delay: float) -> void:
	_delay = respawn_delay


func track(damageable: Damageable, respawn: Callable) -> void:
	_respawners[damageable] = respawn
	damageable.eliminated.connect(func(_event: DamageEvent) -> void:
		_pending[damageable] = _delay
		respawn_scheduled.emit(damageable))


func has_pending() -> bool:
	return not _pending.is_empty()


## Simulation seconds until the entity respawns; 0 when none is pending.
func time_left(damageable: Damageable) -> float:
	return _pending.get(damageable, 0.0)


func step(delta: float) -> void:
	for damageable: Damageable in _pending.keys():
		var remaining: float = _pending[damageable] - delta
		if remaining <= EPSILON:
			_pending.erase(damageable)
			(_respawners[damageable] as Callable).call()
		else:
			_pending[damageable] = remaining
