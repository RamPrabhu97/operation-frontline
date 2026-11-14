class_name CombatMessage
extends Label
## Centre text: "ELIMINATED" plus the respawn countdown while the local player is
## dead (read-only from RespawnController), and a brief "TARGET DOWN" when the
## local player eliminates something. Time advances through advance(delta).

const ELIMINATED_TEXT: String = "ELIMINATED\nRespawn in %d"
const TARGET_DOWN_TEXT: String = "TARGET DOWN"

var _config: CombatHudConfig
var _local: Damageable
var _respawn: RespawnController
var _dead: bool = false
var _target_left: float = 0.0


func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	visible = false


func bind(player: Player, damage_system: DamageSystem, respawn: RespawnController,
		config: CombatHudConfig) -> void:
	_config = config
	_local = player.get_damageable()
	_respawn = respawn
	_local.eliminated.connect(func(_event: DamageEvent) -> void: _show_eliminated())
	player.respawned.connect(_on_respawned)
	damage_system.entity_eliminated.connect(_on_entity_eliminated)


func advance(delta: float) -> void:
	if _dead:
		text = ELIMINATED_TEXT % ceili(_respawn.time_left(_local))
		return
	_target_left -= delta
	if _target_left <= 0.0:
		visible = false
		set_process(false)


func _process(delta: float) -> void:
	advance(delta)


## GameManager tracks the player in RespawnController before the HUD binds, so
## the respawn is already scheduled when this runs.
func _show_eliminated() -> void:
	_dead = true
	text = ELIMINATED_TEXT % ceili(_respawn.time_left(_local))
	visible = true
	set_process(true)


func _on_respawned() -> void:
	_dead = false
	_target_left = 0.0
	visible = false
	set_process(false)


func _on_entity_eliminated(event: DamageEvent) -> void:
	if _dead or event.attacker_id != _local.entity_id or event.victim_id == _local.entity_id:
		return
	text = TARGET_DOWN_TEXT
	_target_left = _config.target_down_duration
	visible = true
	set_process(true)
