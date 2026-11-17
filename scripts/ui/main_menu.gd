class_name MainMenu
extends Control
## Entry screen: Host, Join (IP and port), Play Offline, and a status line
## (errors and "returned from a session" messages). Command-line modes
## (--server, --host, --connect, --bot; see NetLaunchOptions) skip the menu.
## Play Offline loads main.tscn exactly as before (no networking at all).

const GAME_SCENE: String = "res://scenes/main/main.tscn"
const CONFIG_PATH: String = "res://resources/configuration/network_config.tres"

@onready var _name: LineEdit = %NameEdit
@onready var _address: LineEdit = %AddressEdit
@onready var _port: LineEdit = %PortEdit
@onready var _status: Label = %Status


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var config: NetworkConfig = load(CONFIG_PATH)
	_port.text = str(config.default_port)
	_status.text = NetworkGame.menu_message
	NetworkGame.menu_message = ""
	(%HostButton as Button).pressed.connect(_on_host)
	(%JoinButton as Button).pressed.connect(_on_join)
	(%OfflineButton as Button).pressed.connect(_on_offline)
	var options: NetLaunchOptions = NetLaunchOptions.from_args(OS.get_cmdline_user_args(), config.default_port)
	if options == null:
		return
	if not options.errors.is_empty():
		_status.text = "; ".join(options.errors)
		print("[menu] bad arguments: %s" % _status.text)
		if DisplayServer.get_name() == "headless":
			get_tree().quit(2)
		return
	_launch.call_deferred(options)


func _on_offline() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_host() -> void:
	var options: NetLaunchOptions = _options_from_fields(NetRole.Role.HOST)
	if options != null:
		_launch(options)


func _on_join() -> void:
	var options: NetLaunchOptions = _options_from_fields(NetRole.Role.CLIENT)
	if options != null:
		_launch(options)


func _options_from_fields(role: NetRole.Role) -> NetLaunchOptions:
	if not _port.text.is_valid_int() or _port.text.to_int() < 1024 or _port.text.to_int() > 65535:
		_status.text = "Port must be a number from 1024 to 65535."
		return null
	if role == NetRole.Role.CLIENT and _address.text.strip_edges().is_empty():
		_status.text = "Enter the host's IP address."
		return null
	var options: NetLaunchOptions = NetLaunchOptions.new()
	options.role = role
	options.address = _address.text.strip_edges()
	options.port = _port.text.to_int()
	options.player_name = _name.text.strip_edges()
	return options


## Replaces the menu with the game scene in a network role.
func _launch(options: NetLaunchOptions) -> void:
	var game: GameManager = (load(GAME_SCENE) as PackedScene).instantiate() as GameManager
	game.launch = options
	var tree: SceneTree = get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	queue_free()
