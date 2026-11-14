extends IntentSource
## Test-only intent source: tests write `next`, the player reads it each tick.
## wants_jump is an edge, so it is cleared after one tick (like a key press).

var next: PlayerIntent = PlayerIntent.new()


func fill_intent(intent: PlayerIntent) -> void:
	intent.copy_from(next)
	next.wants_jump = false
