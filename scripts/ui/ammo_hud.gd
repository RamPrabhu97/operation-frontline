class_name AmmoHud
extends Control
## Ammo readout for the local player: weapon name, "magazine / reserve" and a
## RELOADING tag. Refreshed on weapon events only (no per-frame work); it reads
## the inventory and never changes it.

var _inventory: WeaponInventory

@onready var _weapon_label: Label = $Panel/Weapon
@onready var _ammo_label: Label = $Panel/Ammo
@onready var _status_label: Label = $Panel/Status


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	visible = false


func set_player(player: Player) -> void:
	_inventory = player.get_weapon_inventory()
	visible = _inventory != null
	if _inventory == null:
		return
	player.weapon_event.connect(_on_weapon_event)
	refresh()


## Text currently shown for the ammo, e.g. "30 / 90" (also used by tests).
func get_ammo_text() -> String:
	return _ammo_label.text


func get_weapon_text() -> String:
	return _weapon_label.text


func is_reloading_shown() -> bool:
	return _status_label.visible


func refresh() -> void:
	var switching: bool = _inventory.state == WeaponInventory.State.SWITCHING
	var slot: int = _inventory.pending_slot if switching else _inventory.current_slot
	if not _inventory.has_slot(slot):
		return
	_weapon_label.text = _inventory.slots[slot].display_name
	_ammo_label.text = "%d / %d" % [_inventory.ammo_in_magazine[slot], _inventory.ammo_reserve[slot]]
	_status_label.visible = _inventory.state == WeaponInventory.State.RELOADING


func _on_weapon_event(_event: WeaponEvent) -> void:
	refresh()
