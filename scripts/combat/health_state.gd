class_name HealthState
extends RefCounted
## Health of one entity. Pure data plus clamping rules; never below 0 or above max.

var max_health: float
var current: float
var alive: bool = true


func _init(maximum: float) -> void:
	max_health = maximum
	reset()


## Applies damage to a living entity. Returns the amount actually applied
## (clamped to the remaining health); 0 when dead or for non-positive amounts.
## Reaching 0 sets alive = false.
func apply_damage(amount: float) -> float:
	if not alive or amount <= 0.0 or not is_finite(amount):
		return 0.0
	var applied: float = minf(amount, current)
	current -= applied
	if current <= 0.0:
		current = 0.0
		alive = false
	return applied


func reset() -> void:
	current = max_health
	alive = true
