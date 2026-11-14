class_name WeaponEvent
extends RefCounted
## Something the weapon simulation decided this tick. Plain data for signals.

enum Type { FIRED, DRY_FIRE, RELOAD_STARTED, RELOAD_FINISHED, SWITCH_STARTED, SWITCH_FINISHED }

var type: Type
## Slot the event concerns (for switches: the target slot).
var slot: int
## Shot sequence number for FIRED, otherwise -1.
var shot_index: int


func _init(event_type: Type, event_slot: int, event_shot_index: int = -1) -> void:
	type = event_type
	slot = event_slot
	shot_index = event_shot_index
