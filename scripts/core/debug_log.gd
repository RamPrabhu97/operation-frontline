class_name DebugLog
extends RefCounted
## Gated debug output. Gameplay code never calls print() directly; it calls
## DebugLog.info(), which is silent unless verbose logging is switched on.
## Errors are never gated: use push_error()/push_warning() for those.

## Enable with the command-line user argument `-- --verbose`, or set it from code/tests.
static var enabled: bool = OS.get_cmdline_user_args().has("--verbose")


static func info(message: String) -> void:
	if enabled:
		print("[debug] ", message)
