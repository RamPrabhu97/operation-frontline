class_name WeaponController
extends RefCounted
## Weapon rules for one player, advanced once per simulation step. Node-free and
## deterministic: everything depends on the intent stream and delta only.
## See docs/PROJECT_ARCHITECTURE.md section 11 for the rule list.

## Float tolerance for timers that should land exactly on a tick boundary.
const EPSILON: float = 0.0001

var inventory: WeaponInventory
## Reused every step; the returned array is valid until the next step.
var _events: Array[WeaponEvent] = []


func _init(weapon_inventory: WeaponInventory) -> void:
	inventory = weapon_inventory


func step(intent: PlayerIntent, delta: float) -> Array[WeaponEvent]:
	_events.clear()
	_advance_timers(delta)
	if intent.requested_weapon_slot != WeaponInventory.NO_SLOT:
		_request_switch(intent.requested_weapon_slot)
	if intent.wants_reload:
		_request_reload()
	_handle_fire(intent.wants_fire, delta)
	return _events


func _advance_timers(delta: float) -> void:
	var inv: WeaponInventory = inventory
	if inv.state == WeaponInventory.State.RELOADING or inv.state == WeaponInventory.State.SWITCHING:
		inv.state_time_left -= delta
		if inv.state_time_left <= EPSILON:
			if inv.state == WeaponInventory.State.RELOADING:
				_finish_reload()
			else:
				_finish_switch()
	elif inv.state == WeaponInventory.State.COOLDOWN and inv.cooldown <= EPSILON:
		inv.state = WeaponInventory.State.READY


func _request_switch(slot: int) -> void:
	var inv: WeaponInventory = inventory
	if not inv.has_slot(slot):
		return
	var switching: bool = inv.state == WeaponInventory.State.SWITCHING
	if (switching and slot == inv.pending_slot) or (not switching and slot == inv.current_slot):
		return
	# Starting a switch cancels a running reload; ammo is untouched.
	inv.state = WeaponInventory.State.SWITCHING
	inv.pending_slot = slot
	inv.state_time_left = inv.slots[slot].switch_time
	_events.append(WeaponEvent.new(WeaponEvent.Type.SWITCH_STARTED, slot))


func _finish_switch() -> void:
	var inv: WeaponInventory = inventory
	inv.current_slot = inv.pending_slot
	inv.pending_slot = WeaponInventory.NO_SLOT
	inv.state = WeaponInventory.State.READY
	inv.state_time_left = 0.0
	inv.cooldown = 0.0
	_events.append(WeaponEvent.new(WeaponEvent.Type.SWITCH_FINISHED, inv.current_slot))


func _request_reload() -> void:
	var inv: WeaponInventory = inventory
	if inv.state != WeaponInventory.State.READY and inv.state != WeaponInventory.State.COOLDOWN:
		return
	var definition: WeaponDefinition = inv.current()
	var slot: int = inv.current_slot
	if inv.ammo_in_magazine[slot] >= definition.magazine_size or inv.ammo_reserve[slot] <= 0:
		return
	inv.state = WeaponInventory.State.RELOADING
	inv.state_time_left = definition.reload_time
	_events.append(WeaponEvent.new(WeaponEvent.Type.RELOAD_STARTED, slot))


func _finish_reload() -> void:
	var inv: WeaponInventory = inventory
	var slot: int = inv.current_slot
	var needed: int = inv.current().magazine_size - inv.ammo_in_magazine[slot]
	var moved: int = mini(needed, inv.ammo_reserve[slot])
	inv.ammo_in_magazine[slot] += moved
	inv.ammo_reserve[slot] -= moved
	inv.state = WeaponInventory.State.READY
	inv.state_time_left = 0.0
	_events.append(WeaponEvent.new(WeaponEvent.Type.RELOAD_FINISHED, slot))


func _handle_fire(wants_fire: bool, delta: float) -> void:
	var inv: WeaponInventory = inventory
	var fresh_press: bool = wants_fire and not inv.fire_held_last_tick
	inv.fire_held_last_tick = wants_fire
	if fresh_press or not wants_fire:
		inv.dry_fired_this_press = false
	var fired: bool = false
	var waiting_on_cooldown: bool = false
	var can_act: bool = inv.state == WeaponInventory.State.READY or inv.state == WeaponInventory.State.COOLDOWN
	if wants_fire and can_act:
		var definition: WeaponDefinition = inv.current()
		var trigger: bool = fresh_press or definition.fire_mode == WeaponDefinition.FireMode.AUTO
		waiting_on_cooldown = trigger and inv.ammo_in_magazine[inv.current_slot] > 0
		if trigger and inv.ammo_in_magazine[inv.current_slot] <= 0:
			if not inv.dry_fired_this_press:
				inv.dry_fired_this_press = true
				_events.append(WeaponEvent.new(WeaponEvent.Type.DRY_FIRE, inv.current_slot))
				if definition.auto_reload_on_dry_fire:
					_request_reload() # no-op when the reserve is empty
		elif trigger and inv.cooldown <= EPSILON:
			inv.ammo_in_magazine[inv.current_slot] -= 1
			inv.cooldown += definition.shot_interval()
			inv.state = WeaponInventory.State.COOLDOWN
			fired = true
			# A shot ends any earlier empty spell, so a held trigger that empties the
			# magazine again dry-fires (and auto-reloads) again.
			inv.dry_fired_this_press = false
			_events.append(WeaponEvent.new(WeaponEvent.Type.FIRED, inv.current_slot, inv.shot_index))
			inv.shot_index += 1
	# Cooldown advances after the fire check, so a shot at tick 0 with a 3-tick
	# interval fires again at tick 3. While the trigger is held, the fractional
	# remainder carries over (exact average rate) only while actually waiting on
	# the cooldown; blocked (reload, switch, empty) or released: no carry at all.
	if fired or waiting_on_cooldown:
		inv.cooldown = maxf(inv.cooldown - delta, -delta)
	else:
		inv.cooldown = maxf(inv.cooldown - delta, 0.0)
