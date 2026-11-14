class_name WeaponInventory
extends RefCounted
## Weapon state for one player: slots, per-slot ammo, current slot and timers.
## Pure data. All rules live in WeaponController; presentation only reads this.

enum State { READY, COOLDOWN, RELOADING, SWITCHING }

const NO_SLOT: int = -1

var slots: Array[WeaponDefinition] = []
var ammo_in_magazine: PackedInt32Array = []
var ammo_reserve: PackedInt32Array = []
var current_slot: int = 0
var state: State = State.READY
## Remaining time of the running reload or switch.
var state_time_left: float = 0.0
## Time until the next shot is allowed; may carry a small negative remainder.
var cooldown: float = 0.0
## Slot being switched to while SWITCHING.
var pending_slot: int = NO_SLOT
## Shots fired so far (seed for spread, ordering for future networking).
var shot_index: int = 0
## Fire input of the previous tick (for fresh-press detection).
var fire_held_last_tick: bool = false
## DRY_FIRE already reported for the current press.
var dry_fired_this_press: bool = false


func _init(definitions: Array[WeaponDefinition]) -> void:
	for definition: WeaponDefinition in definitions:
		slots.append(definition)
		ammo_in_magazine.append(definition.magazine_size)
		ammo_reserve.append(definition.reserve_ammo_start)


func has_slot(slot: int) -> bool:
	return slot >= 0 and slot < slots.size()


func current() -> WeaponDefinition:
	return slots[current_slot] if has_slot(current_slot) else null


func find_by_id(weapon_id: StringName) -> WeaponDefinition:
	for definition: WeaponDefinition in slots:
		if definition.weapon_id == weapon_id:
			return definition
	return null


## Respawn: starting magazine and reserve for every slot, primary slot, READY,
## timers and press tracking cleared. shot_index keeps counting so spread seeds
## and future network ordering never repeat within a session.
func reset() -> void:
	for slot: int in slots.size():
		ammo_in_magazine[slot] = slots[slot].magazine_size
		ammo_reserve[slot] = slots[slot].reserve_ammo_start
	current_slot = 0
	state = State.READY
	state_time_left = 0.0
	cooldown = 0.0
	pending_slot = NO_SLOT
	fire_held_last_tick = false
	dry_fired_this_press = false
