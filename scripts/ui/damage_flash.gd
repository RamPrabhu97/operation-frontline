class_name DamageFlash
extends ColorRect
## Full-screen red flash when the local player takes damage; alpha decays to 0
## over flash_duration. Processes only while visible. Time advances through
## advance(delta) (called from _process; tests call it with fixed steps).

var _config: CombatHudConfig
var _left: float = 0.0


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func bind(damageable: Damageable, config: CombatHudConfig) -> void:
	_config = config
	damageable.damaged.connect(func(_event: DamageEvent) -> void: trigger())


func trigger() -> void:
	_left = _config.flash_duration
	visible = true
	_apply_alpha()
	set_process(true)


func advance(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false
		set_process(false)
		return
	_apply_alpha()


func _process(delta: float) -> void:
	advance(delta)


func _apply_alpha() -> void:
	color = Color(color.r, color.g, color.b, _config.flash_max_alpha * clampf(_left / _config.flash_duration, 0.0, 1.0))
