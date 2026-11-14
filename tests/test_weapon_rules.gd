extends "res://tests/test_case.gd"
## WeaponController rules: fire rate, semi/auto, ammo, dry fire, reload, switching.

const DT: float = 1.0 / 30.0
const E = WeaponEvent.Type

var rifle: WeaponDefinition = load("res://resources/weapons/rifle.tres")
var pistol: WeaponDefinition = load("res://resources/weapons/pistol.tres")


func run(_tree: SceneTree) -> void:
	_test_definitions()
	_test_fire_rate()
	_test_semi_and_auto()
	_test_ammo_and_dry_fire()
	_test_reload()
	_test_switching()
	_test_no_burst_after_block()


func _test_definitions() -> void:
	check(rifle.get_validation_errors().is_empty() and pistol.get_validation_errors().is_empty(), "definitions valid")
	check(rifle.fire_mode == WeaponDefinition.FireMode.AUTO and rifle.rounds_per_minute == 600.0
			and rifle.magazine_size == 30 and rifle.reserve_ammo_start == 90 and rifle.reload_time == 2.0
			and rifle.switch_time == 0.5 and rifle.max_range == 100.0, "rifle matches spec")
	check(pistol.fire_mode == WeaponDefinition.FireMode.SEMI and pistol.rounds_per_minute == 300.0
			and pistol.magazine_size == 12 and pistol.reserve_ammo_start == 48 and pistol.reload_time == 1.4
			and pistol.switch_time == 0.4 and pistol.max_range == 60.0, "pistol matches spec")
	var too_fast: WeaponDefinition = rifle.duplicate()
	too_fast.rounds_per_minute = 2400.0
	check(not too_fast.get_validation_errors().is_empty(), "faster than one shot per step is flagged")


func _test_fire_rate() -> void:
	# Big magazines so only the rate limits the count over 300 ticks (10 s).
	var auto_rifle: WeaponDefinition = _big_mag(rifle)
	check(_count_shots(auto_rifle, 300, func(_t: int) -> bool: return true) == 100,
			"rifle 600 RPM: 100 shots in 300 ticks (every 3 ticks)")
	var semi_pistol: WeaponDefinition = _big_mag(pistol)
	check(_count_shots(semi_pistol, 300, func(t: int) -> bool: return t % 2 == 0) == 50,
			"pistol 300 RPM with a fresh press every 2 ticks: 50 shots (every 6 ticks)")
	var odd: WeaponDefinition = _big_mag(rifle)
	odd.rounds_per_minute = 700.0 # 2.57 ticks per shot: must not drift to 3 or 2
	var shots: int = _count_shots(odd, 300, func(_t: int) -> bool: return true)
	check(absi(shots - 117) <= 1, "700 RPM averages correctly (got %d, expected ~117)" % shots)
	var cap: WeaponDefinition = _big_mag(rifle)
	cap.rounds_per_minute = 1800.0
	check(_count_shots(cap, 30, func(_t: int) -> bool: return true) == 30, "cap: one shot per step at 1800 RPM")


func _test_semi_and_auto() -> void:
	check(_count_shots(pistol, 60, func(_t: int) -> bool: return true) == 1, "semi: holding does not repeat")
	check(_count_shots(rifle, 9, func(_t: int) -> bool: return true) == 3, "auto: fires while held")
	check(_count_shots(rifle, 30, func(t: int) -> bool: return t < 4) == 2, "auto: stops on release")
	# A semi press during cooldown is dropped, not buffered.
	check(_count_shots(pistol, 6, func(t: int) -> bool: return t == 0 or t == 2) == 1, "semi: press during cooldown dropped")


func _test_ammo_and_dry_fire() -> void:
	var c: WeaponController = _controller()
	var manual: WeaponDefinition = rifle.duplicate() # auto-reload: see test_auto_reload.gd
	manual.auto_reload_on_dry_fire = false
	c.inventory.slots[0] = manual
	var intent: PlayerIntent = PlayerIntent.new()
	intent.wants_fire = true
	var counts: Dictionary = _run(c, intent, 200)
	check(counts.get(E.FIRED, 0) == 30 and c.inventory.ammo_in_magazine[0] == 0, "30 shots empty the rifle magazine")
	check(counts.get(E.DRY_FIRE, 0) == 1, "one DRY_FIRE per press while held empty")
	check(c.inventory.shot_index == 30, "shot_index counts shots")
	intent.wants_fire = false
	_run(c, intent, 1)
	intent.wants_fire = true
	check(_run(c, intent, 3).get(E.DRY_FIRE, 0) == 1, "a new press dry-fires again")


func _test_reload() -> void:
	var c: WeaponController = _controller()
	var inv: WeaponInventory = c.inventory
	var intent: PlayerIntent = PlayerIntent.new()
	intent.wants_reload = true
	check(_run(c, intent, 1).is_empty(), "reload rejected when the magazine is full")
	inv.ammo_in_magazine[0] = 5
	check(_run(c, intent, 1).get(E.RELOAD_STARTED, 0) == 1, "reload starts")
	intent.wants_reload = false
	intent.wants_fire = true
	var during: Dictionary = _run(c, intent, 59)
	check(not during.has(E.FIRED) and inv.ammo_in_magazine[0] == 5, "no firing and no ammo change during reload")
	intent.wants_fire = false # AUTO held through a reload would (correctly) fire on completion.
	check(_run(c, intent, 1).get(E.RELOAD_FINISHED, 0) == 1, "reload finishes 60 ticks (2.0 s) after it started")
	check(inv.ammo_in_magazine[0] == 30 and inv.ammo_reserve[0] == 65, "25 rounds moved at completion")

	inv.ammo_in_magazine[0] = 0
	inv.ammo_reserve[0] = 5
	intent.wants_fire = false
	intent.wants_reload = true
	_run(c, intent, 1)
	intent.wants_reload = false
	_run(c, intent, 60)
	check(inv.ammo_in_magazine[0] == 5 and inv.ammo_reserve[0] == 0, "partial reload from low reserve")
	inv.ammo_in_magazine[0] = 0
	intent.wants_reload = true
	check(_run(c, intent, 1).is_empty(), "reload rejected with empty reserve")


func _test_switching() -> void:
	var c: WeaponController = _controller()
	var inv: WeaponInventory = c.inventory
	var intent: PlayerIntent = PlayerIntent.new()
	intent.wants_fire = true
	_run(c, intent, 13) # 5 rifle shots (ticks 0,3,6,9,12)
	intent.wants_fire = false
	check(inv.ammo_in_magazine[0] == 25, "5 rifle shots fired")
	intent.requested_weapon_slot = 0
	check(_run(c, intent, 1).is_empty(), "selecting the equipped slot does nothing")

	intent.requested_weapon_slot = 1
	check(_run(c, intent, 1).get(E.SWITCH_STARTED, 0) == 1, "switch to pistol starts")
	intent.requested_weapon_slot = -1
	intent.wants_fire = true
	intent.wants_reload = true
	var during: Dictionary = _run(c, intent, 11)
	check(not during.has(E.FIRED) and not during.has(E.RELOAD_STARTED), "no fire or reload while switching")
	intent.wants_fire = false
	intent.wants_reload = false
	check(_run(c, intent, 1).get(E.SWITCH_FINISHED, 0) == 1 and inv.current_slot == 1, "switch finishes 12 ticks (0.4 s) after it started")
	for _i: int in 2:
		intent.wants_fire = true
		_run(c, intent, 1)
		intent.wants_fire = false
		_run(c, intent, 6)
	check(inv.ammo_in_magazine[1] == 10, "2 pistol shots fired")

	# Back to the rifle: its ammo persisted. Then reload and cancel it by switching.
	intent.requested_weapon_slot = 0
	_run(c, intent, 1)
	intent.requested_weapon_slot = -1
	_run(c, intent, 15)
	check(inv.current_slot == 0 and inv.ammo_in_magazine[0] == 25 and inv.ammo_in_magazine[1] == 10,
			"per-weapon ammo persists across switches")
	intent.wants_reload = true
	_run(c, intent, 1)
	intent.wants_reload = false
	_run(c, intent, 20)
	intent.requested_weapon_slot = 1
	var cancelled: Dictionary = _run(c, intent, 1)
	intent.requested_weapon_slot = -1
	var after: Dictionary = _run(c, intent, 60)
	check(cancelled.has(E.SWITCH_STARTED) and not after.has(E.RELOAD_FINISHED), "switching cancels the reload")
	check(inv.ammo_in_magazine[0] == 25 and inv.ammo_reserve[0] == 90, "cancelled reload changes no ammo")


func _controller() -> WeaponController:
	var defs: Array[WeaponDefinition] = [rifle, pistol]
	return WeaponController.new(WeaponInventory.new(defs))


func _big_mag(source: WeaponDefinition) -> WeaponDefinition:
	var copy: WeaponDefinition = source.duplicate()
	copy.magazine_size = 100000
	return copy


## Fires a single weapon for `ticks` with fire held when held_at(tick) is true.
func _count_shots(definition: WeaponDefinition, ticks: int, held_at: Callable) -> int:
	var defs: Array[WeaponDefinition] = [definition]
	var c: WeaponController = WeaponController.new(WeaponInventory.new(defs))
	var intent: PlayerIntent = PlayerIntent.new()
	var shots: int = 0
	for t: int in ticks:
		intent.wants_fire = held_at.call(t)
		for event: WeaponEvent in c.step(intent, DT):
			if event.type == E.FIRED:
				shots += 1
	return shots


## Steps `ticks` times with the same intent; returns {event type: count}.
func _run(c: WeaponController, intent: PlayerIntent, ticks: int) -> Dictionary:
	var counts: Dictionary = {}
	for _t: int in ticks:
		for event: WeaponEvent in c.step(intent, DT):
			counts[event.type] = counts.get(event.type, 0) + 1
	return counts


## Holding fire through a reload must not bank cooldown credit: on completion the
## rifle fires immediately, then exactly every 3 ticks (shots on ticks 0, 3, 6).
func _test_no_burst_after_block() -> void:
	var c: WeaponController = _controller()
	var intent: PlayerIntent = PlayerIntent.new()
	c.inventory.ammo_in_magazine[0] = 10
	intent.wants_reload = true
	_run(c, intent, 1)
	intent.wants_reload = false
	intent.wants_fire = true
	_run(c, intent, 59)
	var shot_ticks: Array = []
	for t: int in 7:
		for event: WeaponEvent in c.step(intent, DT):
			if event.type == E.FIRED:
				shot_ticks.append(t)
	check(shot_ticks == [0, 3, 6], "AUTO held through reload resumes at the normal rate %s" % [shot_ticks])
