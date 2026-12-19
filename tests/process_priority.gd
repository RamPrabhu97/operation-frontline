extends RefCounted
## Test helper for multi-process tests. Windows 11 throttles hidden windowless
## processes at Normal priority (an empty headless server's physics step:
## 13 ms at Normal, 3 ms AboveNormal, 1.4 ms High), which stalls them for
## 100-300 ms. Spawned servers get High (as build/start_server.bat starts the
## real one) and bots AboveNormal (they stand in for foreground game windows).
## One PowerShell call; does nothing off Windows. Godot has no priority API.


static func raise(server_pids: Array[int], client_pids: Array[int]) -> void:
	if OS.get_name() != "Windows":
		return
	var commands: PackedStringArray = []
	for pid: int in server_pids:
		commands.append("(Get-Process -Id %d).PriorityClass='High'" % pid)
	for pid: int in client_pids:
		commands.append("(Get-Process -Id %d).PriorityClass='AboveNormal'" % pid)
	OS.execute("powershell", ["-NoProfile", "-Command", "; ".join(commands)])
