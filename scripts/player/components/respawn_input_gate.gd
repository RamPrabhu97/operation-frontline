class_name RespawnInputGate
extends RefCounted
## After a respawn, actions still held (or re-sent) from before must be released
## before they act again: fire, jump, reload, weapon switch and crouch. Movement,
## run, aim and look pass through. Applied inside the authoritative tick, so a
## server gets the same rule whatever the intent source sends.

const BIT_FIRE: int = 1
const BIT_JUMP: int = 2
const BIT_RELOAD: int = 4
const BIT_SWITCH: int = 8
const BIT_CROUCH: int = 16

var _fire: bool = false
var _jump: bool = false
var _reload: bool = false
var _switch: bool = false
var _crouch: bool = false
## Reused copy handed to the simulation while any action is still gated.
var _filtered: PlayerIntent = PlayerIntent.new()


## Respawn: every gated action must be seen released first.
func arm() -> void:
	_fire = true
	_jump = true
	_reload = true
	_switch = true
	_crouch = true


func is_armed() -> bool:
	return _fire or _jump or _reload or _switch or _crouch


## Returns the intent to simulate: the original when nothing is gated, else a
## copy with the still-held actions removed. An action is released for good on
## the first tick it is not active.
func filter(intent: PlayerIntent) -> PlayerIntent:
	if not is_armed():
		return intent
	_fire = _fire and intent.wants_fire
	_jump = _jump and intent.wants_jump
	_reload = _reload and intent.wants_reload
	_switch = _switch and intent.requested_weapon_slot != WeaponInventory.NO_SLOT
	_crouch = _crouch and intent.wants_crouch
	_filtered.copy_from(intent)
	if _fire:
		_filtered.wants_fire = false
	if _jump:
		_filtered.wants_jump = false
	if _reload:
		_filtered.wants_reload = false
	if _switch:
		_filtered.requested_weapon_slot = WeaponInventory.NO_SLOT
	if _crouch:
		_filtered.wants_crouch = false
	return _filtered


## The gated actions as a bit mask (PlayerSimState.gate_bits).
func get_bits() -> int:
	return (BIT_FIRE if _fire else 0) | (BIT_JUMP if _jump else 0) | (BIT_RELOAD if _reload else 0) \
			| (BIT_SWITCH if _switch else 0) | (BIT_CROUCH if _crouch else 0)


func set_bits(bits: int) -> void:
	_fire = bits & BIT_FIRE != 0
	_jump = bits & BIT_JUMP != 0
	_reload = bits & BIT_RELOAD != 0
	_switch = bits & BIT_SWITCH != 0
	_crouch = bits & BIT_CROUCH != 0
