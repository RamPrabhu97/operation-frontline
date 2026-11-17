class_name IntentSource
extends Node
## Base type for anything that produces a PlayerIntent each simulation tick:
## local keyboard/mouse (LocalInputSource), scripted tests, and in a later
## phase the network (server-side intents received from clients) or touch UI.
## Player calls fill_intent() once per physics tick.


func fill_intent(_intent: PlayerIntent) -> void:
	pass


## Respawn: forget any held/latched input state the source keeps (e.g. a crouch
## toggle). The simulation separately requires held actions to be released.
func reset_held_state() -> void:
	pass
