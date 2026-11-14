extends IntentSource
## Test-only intent source: tests write `next`, the player reads it each tick.
## wants_jump, wants_reload and requested_weapon_slot are edges, so they are
## cleared after one tick (like a key press).

var next: PlayerIntent = PlayerIntent.new()


func fill_intent(intent: PlayerIntent) -> void:
	intent.copy_from(next)
	next.wants_jump = false
	next.wants_reload = false
	next.requested_weapon_slot = -1
