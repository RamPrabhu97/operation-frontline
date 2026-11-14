extends RefCounted
## Minimal test base (no addons). Subclasses override run(); it may await.

var failures: PackedStringArray = []
var checks: int = 0


func run(_tree: SceneTree) -> void:
	pass


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func check_near(actual: float, expected: float, tolerance: float, message: String) -> void:
	check(absf(actual - expected) <= tolerance,
			"%s (expected %.4f +/- %.4f, got %.4f)" % [message, expected, tolerance, actual])
