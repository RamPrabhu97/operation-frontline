#!/usr/bin/env bash
# Usage (Git Bash, from anywhere): bash tests/startup_measure.sh   -- each run opens the game window for 30 s.
# Measures launch -> first frame and launch -> stable 30 FPS, cold vs warm shader cache.
cd ~/OperationFrontline
G=/c/Tools/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
CACHE="$APPDATA/Godot/app_userdata/Operation Frontline/shader_cache"
run() { # label, cold(1/0), command...
  local label=$1 cold=$2; shift 2
  [ "$cold" = 1 ] && rm -rf "$CACHE"
  local t0=$(date +%s%3N)
  echo "=== $label (cache: $([ "$cold" = 1 ] && echo cold || echo warm))"
  "$@" --print-fps --quit-after 900 2>&1 | while IFS= read -r line; do
    case "$line" in *"FPS"*|*"ERROR"*|*"WARNING"*) echo "$(( $(date +%s%3N) - t0 ))ms  $line";; esac
  done
  echo "total_runtime=$(( $(date +%s%3N) - t0 ))ms"
}
run "editor-binary run" 1 $G --path .
run "editor-binary run" 0 $G --path .
run "exported exe" 1 ./build/OperationFrontline.exe
run "exported exe" 0 ./build/OperationFrontline.exe
