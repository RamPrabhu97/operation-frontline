class_name HitMarker
extends Control
## X at the crosshair when the local player's shot damages another entity:
## hit colour, head-hit colour, or elimination colour. Driven by DamageEvents
## (DamageSystem.damage_applied), never by the shot result alone.

var _config: CombatHudConfig
var _local_id: int = 0
var _left: float = 0.0
var _color: Color = Color.WHITE

@onready var _bars: Array[ColorRect] = [$BarA as ColorRect, $BarB as ColorRect]


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	visible = false


func bind(local_id: int, damage_system: DamageSystem, config: CombatHudConfig) -> void:
	_local_id = local_id
	_config = config
	damage_system.damage_applied.connect(_on_damage_applied)


func get_color() -> Color:
	return _color


func advance(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		visible = false
		set_process(false)


func _process(delta: float) -> void:
	advance(delta)


func _on_damage_applied(event: DamageEvent) -> void:
	if event.attacker_id != _local_id or event.victim_id == _local_id:
		return
	if event.eliminated:
		_color = _config.elimination_color
	elif event.zone == HitZone.Zone.HEAD:
		_color = _config.head_hit_color
	else:
		_color = _config.hit_color
	for bar: ColorRect in _bars:
		bar.color = _color
	_left = _config.hit_marker_duration
	visible = true
	set_process(true)
