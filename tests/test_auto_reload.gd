extends "res://tests/test_case.gd"
## WeaponDefinition.auto_reload_on_dry_fire: a dry-fire press on an empty magazine
## also starts a reload when reserve > 0. Flag on and off, empty reserve, the
## semi pistol, and a switch cancelling the auto-started reload.

const DT: float = 1.0 / 30.0
const E = WeaponEvent.Type

var rifle: WeaponDefinition = load("res://resources/weapons/rifle.tres")
var pistol: WeaponDefinition = load("res://resources/weapons/pistol.tres")


func run(_tree: SceneTree) -> void:
	check(rifle.auto_reload_on_dry_fire and pistol.auto_reload_on_dry_fire, "auto-reload is on for both shipped weapons")
	_test_flag_on()
	_test_flag_off()
	_test_empty_reserve()
	_test_semi_pistol()
	_test_switch_cancels()
	_test_held_through_two_magazines()


func _test_flag_on() -> void:
	var c: WeaponController = _empty_controller(rifle, 90)
	var intent: PlayerIntent = PlayerIntent.new()
	intent.wants_fire = true
	var first: Array[int] = _step_types(c, intent)
	check(first == [E.DRY_FIRE, E.RELOAD_STARTED], "on: dry fire also starts a reload, same tick (got %s)" % [first])
	check(c.inventory.state == WeaponInventory.State.RELOADING, "on: weapon is reloading")
	intent.wants_fire = false
	var counts: Dictionary = _run(c, intent, 59)
	check(not counts.has(E.RELOAD_STARTED) and not counts.has(E.DRY_FIRE), "on: one reload per press, nothing repeats")
	check(_run(c, intent, 1).get(E.RELOAD_FINISHED, 0) == 1, "on: reload completes after reload_time (60 ticks)")
	check(c.inventory.ammo_in_magazine[0] == 30 and c.inventory.ammo_reserve[0] == 60, "on: 30 rounds moved at completion")


func _test_flag_off() -> void:
	var manual: WeaponDefinition = rifle.duplicate()
	manual.auto_reload_on_dry_fire = false
	var c: WeaponController = _empty_controller(manual, 90)
	var intent: PlayerIntent = PlayerIntent.new()
	intent.wants_fire = true
	var counts: Dictionary = _run(c, intent, 90)
	check(counts.get(E.DRY_FIRE, 0) == 1 and not counts.has(E.RELOAD_STARTED), "off: dry fire only, no reload")
	check(c.inventory.ammo_in_magazine[0] == 0 and c.inventory.ammo_reserve[0] == 90, "off: ammo unchanged")
	intent.wants_fire = false
	intent.wants_reload = true
	check(_run(c, intent, 1).get(E.RELOAD_STARTED, 0) == 1, "off: R still reloads")


func _test_empty_reserve() -> void:
	var c: WeaponController = _empty_controller(rifle, 0)
	var intent: PlayerIntent = PlayerIntent.new()
	intent.wants_fire = true
	var counts: Dictionary = _run(c, intent, 30)
	check(counts.get(E.DRY_FIRE, 0) == 1 and not counts.has(E.RELOAD_STARTED), "reserve 0: dry fire, no reload")
	check(c.inventory.state != WeaponInventory.State.RELOADING, "reserve 0: weapon not reloading")


func _test_semi_pistol() -> void:
	var c: WeaponController = _empty_controller(pistol, 48)
	var intent: PlayerIntent = PlayerIntent.new()
	intent.wants_fire = true
	check(_step_types(c, intent) == [E.DRY_FIRE, E.RELOAD_STARTED], "semi pistol: a dry press starts the reload")
	intent.wants_fire = false
	_run(c, intent, 42) # 1.4 s
	check(c.inventory.ammo_in_magazine[0] == 12 and c.inventory.ammo_reserve[0] == 36, "semi pistol: reloaded 12 rounds")


func _test_switch_cancels() -> void:
	var defs: Array[WeaponDefinition] = [rifle, pistol]
	var c: WeaponController = WeaponController.new(WeaponInventory.new(defs))
	c.inventory.ammo_in_magazine[0] = 0
	var intent: PlayerIntent = PlayerIntent.new()
	intent.wants_fire = true
	check(_step_types(c, intent).has(E.RELOAD_STARTED), "auto-reload started before the switch")
	intent.wants_fire = false
	_run(c, intent, 20)
	intent.requested_weapon_slot = 1
	var switched: Dictionary = _run(c, intent, 1)
	intent.requested_weapon_slot = -1
	var after: Dictionary = _run(c, intent, 60)
	check(switched.has(E.SWITCH_STARTED) and not after.has(E.RELOAD_FINISHED), "switching cancels the auto-started reload")
	check(c.inventory.ammo_in_magazine[0] == 0 and c.inventory.ammo_reserve[0] == 90, "cancelled auto-reload changes no ammo")


## Regression (found in Phase 3C): with the trigger held, the second empty
## magazine must dry-fire and auto-reload again, not stall until a re-press.
func _test_held_through_two_magazines() -> void:
	var defs: Array[WeaponDefinition] = [rifle]
	var c: WeaponController = WeaponController.new(WeaponInventory.new(defs))
	var intent: PlayerIntent = PlayerIntent.new()
	intent.wants_fire = true
	# 30 shots (90 ticks) + reload (60) + 30 shots (90) + reload (60) + margin, trigger never released.
	var counts: Dictionary = _run(c, intent, 330)
	check(counts.get(E.RELOAD_STARTED, 0) == 2 and counts.get(E.DRY_FIRE, 0) == 2,
			"held trigger: each empty magazine dry-fires and auto-reloads (reloads %d, dry %d)" % [
			counts.get(E.RELOAD_STARTED, 0), counts.get(E.DRY_FIRE, 0)])
	check(counts.get(E.FIRED, 0) >= 60 and c.inventory.ammo_reserve[0] == 30, "held trigger keeps firing across magazines")


## Single-slot controller with an empty magazine and the given reserve.
func _empty_controller(definition: WeaponDefinition, reserve: int) -> WeaponController:
	var defs: Array[WeaponDefinition] = [definition]
	var c: WeaponController = WeaponController.new(WeaponInventory.new(defs))
	c.inventory.ammo_in_magazine[0] = 0
	c.inventory.ammo_reserve[0] = reserve
	return c


## One step; returns the event types in order.
func _step_types(c: WeaponController, intent: PlayerIntent) -> Array[int]:
	var types: Array[int] = []
	for event: WeaponEvent in c.step(intent, DT):
		types.append(event.type)
	return types


## Steps `ticks` times with the same intent; returns {event type: count}.
func _run(c: WeaponController, intent: PlayerIntent, ticks: int) -> Dictionary:
	var counts: Dictionary = {}
	for _t: int in ticks:
		for event: WeaponEvent in c.step(intent, DT):
			counts[event.type] = counts.get(event.type, 0) + 1
	return counts
