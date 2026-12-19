# TEST TOOL. Phase 4D load test: a headless dedicated server plus N headless
# bot clients (real network clients, "mixed" route: endless walk/run/jump/crouch)
# as OS processes on this PC, optionally plus one windowed client (a bot too,
# so it moves without a person). Measures, over a steady window after every
# bot has joined:
#   server: physics-step time avg/worst and overruns (NetPerfSampler), stalls,
#           process CPU % and RAM (two Get-Process samples), outgoing KB/s
#   bots:   downstream/upstream KB/s, corrections, snaps, stalls
#   windowed client (with -Windowed): FPS avg/min, draw calls, RAM, net work/tick
# Usage (from the project root, PowerShell):
#   powershell -File tools/load_test.ps1 -Bots 10 [-Window 30] [-Windowed] [-Port 27800]
# Logs and reports: tests/logs/load/bots_<N>/ (git-ignored).
param(
	[int]$Bots = 5,
	[int]$Window = 30,
	[switch]$Windowed,
	[int]$Port = 27800,
	# The real engine exe (not the _console wrapper), so the PIDs are the game processes.
	[string]$Godot = "C:\Tools\Godot\4.7.2\Godot_v4.7.2-stable_win64.exe"
)
$ErrorActionPreference = "Stop"
# This driver must outrank the AboveNormal bots, or it is starved and samples late.
(Get-Process -Id $PID).PriorityClass = "High"
$root = Split-Path -Parent $PSScriptRoot
$out = Join-Path $root "tests\logs\load\bots_$Bots$(if ($Windowed) { '_windowed' })"
New-Item -ItemType Directory -Force $out | Out-Null
Get-ChildItem $out -File | Remove-Item -Force

$stagger = 0.6                                       # pause between bot launches (s)
$launchCost = 1.8                                    # measured: pause + Start-Process + priority, per bot
$joinTime = [math]::Ceiling(3 + $Bots * $launchCost) + 12  # server start + launches + last level load
$serverSeconds = $joinTime + $Window + 2
# Windows 11 throttles hidden windowless processes at Normal priority (measured:
# an empty headless server's physics step 13 ms at Normal, 3 ms AboveNormal, 1.4 ms
# High). The server runs High, as build/start_server.bat starts it; bots, which
# stand in for foreground game windows, run AboveNormal.
function Start-Godot([string[]]$GameArgs, [string]$Label, [string]$Priority, [switch]$Window) {
	$all = @()
	if (-not $Window) { $all += "--headless" }
	$all += @("--path", "`"$root`"", "--") + $GameArgs
	$p = Start-Process -FilePath $Godot -ArgumentList $all -PassThru -WindowStyle Hidden `
		-RedirectStandardOutput (Join-Path $out "$Label.log") -RedirectStandardError (Join-Path $out "$Label.err")
	try { $p.PriorityClass = $Priority } catch { Write-Warning "${Label}: could not set priority $Priority" }
	return $p
}

$serverStart = Get-Date
function Wait-Until([double]$secondsAfterServerStart) {
	$left = $secondsAfterServerStart - ((Get-Date) - $serverStart).TotalSeconds
	if ($left -gt 0) { Start-Sleep -Milliseconds ([int]($left * 1000)) }
}
function Get-Remaining([double]$extra) { [math]::Round([math]::Max(5, $serverSeconds - ((Get-Date) - $serverStart).TotalSeconds + $extra)) }
$server = Start-Godot @("--server", "--port=$Port", "--seconds=$serverSeconds", "--warmup=$joinTime",
	"--report=`"$(Join-Path $out 'server.txt')`"") "server" "High"
Wait-Until 3
$clients = @()
for ($i = 1; $i -le $Bots; $i++) {
	$clients += Start-Godot @("--bot", "--connect=127.0.0.1:$Port", "--script=mixed", "--name=Bot$i",
		"--seconds=$(Get-Remaining 4)", "--report=`"$(Join-Path $out "bot$i.txt")`"") "bot$i" "AboveNormal"
	Start-Sleep -Milliseconds ([int]($stagger * 1000))
}
$win = $null
if ($Windowed) {
	$win = Start-Godot @("--bot", "--connect=127.0.0.1:$Port", "--script=mixed", "--name=Windowed",
		"--seconds=$(Get-Remaining 4)", "--warmup=10", "--report=`"$(Join-Path $out 'windowed.txt')`"") "windowed" "Normal" -Window
}
$launched = ((Get-Date) - $serverStart).TotalSeconds
if ($launched -gt $joinTime - 10) { Write-Warning ("last client launched at {0:N0} s; the steady window starts at {1} s: late joins fall inside it" -f $launched, $joinTime) }

# CPU/RAM over the steady window [joinTime + 1, serverSeconds - 2] (the server's sampler starts at joinTime).
Wait-Until ($joinTime + 1)
$watched = @($server) + $clients + @($win | Where-Object { $_ })
# One Get-Process call per sample for all PIDs: under full CPU load a call per
# process takes most of a second, and the clients would quit mid-sample.
$ids = @($watched | ForEach-Object Id)
# Values are copied at sample time (Process properties are read live on access).
function Get-Snapshot {
	# Get-Process, not CIM: a WMI query stalled the server for 2 s under load.
	$map = @{}
	foreach ($q in @(Get-Process -Id $ids -ErrorAction SilentlyContinue)) {
		$map[$q.Id] = [pscustomobject]@{ Cpu = $q.TotalProcessorTime.TotalSeconds; Ram = [double]$q.WorkingSet64 }
	}
	return $map
}
$first = Get-Snapshot; $t0 = Get-Date
Wait-Until ($serverSeconds - 5)
$last = Get-Snapshot
$span = ((Get-Date) - $t0).TotalSeconds
$cpu = @{}; $ram = @{}
foreach ($id in $ids) {
	if ($first.ContainsKey($id) -and $last.ContainsKey($id)) {
		$cpu[$id] = ($last[$id].Cpu - $first[$id].Cpu) / $span * 100
		$ram[$id] = $last[$id].Ram / 1MB
	}
}
$machine = (Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average
foreach ($p in $watched) { if (-not $p.WaitForExit(60000)) { $p.Kill() } }

function Read-Kv([string]$path, [string]$prefix) {
	$kv = @{}
	if (-not (Test-Path $path)) { return $kv }
	foreach ($line in Get-Content $path) {
		if ($line.StartsWith("$prefix ")) {
			foreach ($tok in $line.Split(" ")) { if ($tok.Contains("=")) { $k, $v = $tok.Split("=", 2); $kv[$k] = ($v -replace "(ms|KB/s|MB|ms/tick)$", "") } }
		}
	}
	return $kv
}
$sp = Read-Kv (Join-Path $out "server.txt") "perf"
$ss = Read-Kv (Join-Path $out "server.txt") "stats"
$players = @(Get-Content (Join-Path $out "server.txt") -ErrorAction SilentlyContinue | Where-Object { $_.StartsWith("player ") })
$repeated = 0; $neutral = 0
foreach ($line in $players) { $f = $line.Split(" "); $repeated += [int]$f[7]; $neutral += [int]$f[9] }
$down = @(); $up = @(); $corr = 0; $snaps = 0; $botStalls = 0; $connected = 0
for ($i = 1; $i -le $Bots; $i++) {
	$path = Join-Path $out "bot$i.txt"
	$s = Read-Kv $path "stats"
	if ($s.Count -gt 0 -and (Get-Content $path | Where-Object { $_.StartsWith("own ") })) { $connected++ }
	if ($s.ContainsKey("in_avg")) { $down += [double]$s["in_avg"]; $up += [double]$s["out_avg"]; $botStalls += [int]$s["stalls"] }
	$pl = Get-Content $path -ErrorAction SilentlyContinue | Where-Object { $_.StartsWith("prediction ") }
	if ($pl) { $f = "$pl".Split(" "); $corr += [int]$f[2]; $snaps += [int]$f[4] }
}
$botCpu = ($clients | ForEach-Object { $cpu[$_.Id] } | Measure-Object -Sum).Sum
$sampled = @($clients | Where-Object { $cpu.ContainsKey($_.Id) }).Count
"  bot cpu % (sampled $sampled of $($clients.Count)): $(($clients | ForEach-Object { if ($cpu.ContainsKey($_.Id)) { "{0:N0}" -f $cpu[$_.Id] } else { "x" } }) -join " ")"
"LOAD bots=$Bots connected=$connected server_players=$($players.Count) window=${span}s machine_load=$machine%"
"  server: physics_avg=$($sp['physics_avg'])ms physics_worst=$($sp['physics_worst'])ms overruns=$($sp['overruns'])/$($sp['ticks']) stalls=$($ss['stalls']) worst_gap=$($ss['worst_gap'])ms cpu=$('{0:N1}' -f $cpu[$server.Id])% ram=$('{0:N0}' -f $ram[$server.Id])MB out=$($ss['out'])KB/s (session avg $($ss['out_avg'])KB/s) objects=$($sp['objects_first'])->$($sp['objects_last'])"
"  input buffers: repeated=$repeated neutral=$neutral (all players, whole run)"
if ($down.Count -gt 0) {
	"  per bot: down avg=$('{0:N1}' -f ($down | Measure-Object -Average).Average) max=$('{0:N1}' -f ($down | Measure-Object -Maximum).Maximum)KB/s up avg=$('{0:N2}' -f ($up | Measure-Object -Average).Average)KB/s corrections=$corr snaps=$snaps stalls=$botStalls; all bots cpu=$('{0:N0}' -f $botCpu)%"
}
if ($win) {
	$wp = Read-Kv (Join-Path $out "windowed.txt") "perf"
	$ws = Read-Kv (Join-Path $out "windowed.txt") "stats"
	"  windowed: fps_avg=$($wp['fps_avg']) fps_min=$($wp['fps_min']) draw_calls_max=$($wp['draw_calls_max']) static_max=$($wp['static_max'])MB ram=$('{0:N0}' -f $ram[$win.Id])MB cpu=$('{0:N1}' -f $cpu[$win.Id])% net_work=$($ws['net_work'])ms/tick down=$($ws['in_avg'])KB/s corrections=$($ws['corrections']) stalls=$($ws['stalls'])"
}
