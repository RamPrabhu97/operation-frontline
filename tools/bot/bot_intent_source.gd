class_name BotIntentSource
extends IntentSource
## TEST TOOL: the local intent of a bot client (a real NetSession + NetClient
## process) comes from a scripted route instead of the keyboard and mouse.

var route: String
var tick: int = 0


func _init(route_name: String) -> void:
	route = route_name


func fill_intent(intent: PlayerIntent) -> void:
	BotRoutes.fill(route, tick, intent)
	tick += 1
