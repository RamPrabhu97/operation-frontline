class_name NetRole
extends RefCounted
## The session role. Gameplay code asks these questions instead of calling
## multiplayer.is_server() (architecture §13.1 item 7).

enum Role { OFFLINE, SERVER, CLIENT, HOST }


## Owns the authoritative simulation (offline counts: it is its own authority).
static func is_authority(role: Role) -> bool:
	return role != Role.CLIENT


## Has a player controlled on this machine (a dedicated server has none).
static func has_local_player(role: Role) -> bool:
	return role != Role.SERVER


static func is_networked(role: Role) -> bool:
	return role != Role.OFFLINE


static func display_name(role: Role) -> String:
	return Role.keys()[role].capitalize()
