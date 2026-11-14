#!/usr/bin/env bash
# Runs tests/run_all.gd N times and keeps every run's full output.
#   tests/repeat_suite.sh 30            # 30 sequential runs
#   tests/repeat_suite.sh 10 parallel   # 10 runs, each beside a second suite (CPU contention)
# Logs: tests/logs/<label>_<n>.log (git-ignored). Prints a pass/fail tally; exit 1 on any failure.
set -u
cd "$(dirname "$0")/.."
G="${G:-/c/Tools/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe}"
count="${1:-10}"
mode="${2:-sequential}"
mkdir -p tests/logs
pass=0; fail=0
for i in $(seq -w 1 "$count"); do
	if [ "$mode" = "parallel" ]; then
		"$G" --headless --path . --script res://tests/run_all.gd > "tests/logs/${mode}_${i}_load.log" 2>&1 &
		load_pid=$!
	fi
	"$G" --headless --path . --script res://tests/run_all.gd > "tests/logs/${mode}_${i}.log" 2>&1
	status=$?
	if [ "$mode" = "parallel" ]; then
		wait "$load_pid" || { echo "run $i: load suite FAILED (tests/logs/${mode}_${i}_load.log)"; fail=$((fail+1)); }
	fi
	if [ $status -eq 0 ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "run $i FAILED (tests/logs/${mode}_${i}.log)"; fi
done
echo "$mode: $count runs, pass=$pass fail=$fail (parallel mode also counts load-suite failures)"
[ $fail -eq 0 ]
