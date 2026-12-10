#!/bin/bash
# Runs the automated test suite headless. Usage: tools/run_tests.sh [unit|soak|all] [episodes]
# Requires `godot` (4.7.x) on PATH, or set GODOT=/path/to/godot.
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
MODE="${1:-unit}"
run() {  # scene, watchdog seconds
  "$GODOT" --headless --path . --fixed-fps 60 "$1" "${@:3}" &
  local pid=$!
  ( sleep "$2"; kill "$pid" 2>/dev/null && echo "WATCHDOG: killed after $2 s (hang?)" ) &
  local dog=$!
  wait "$pid"; local code=$?
  kill "$dog" 2>/dev/null
  return $code
}
code=0
if [ "$MODE" = "unit" ] || [ "$MODE" = "all" ]; then
  run res://tests/test_runner.tscn 300 || code=$?
fi
if [ "$MODE" = "soak" ] || [ "$MODE" = "all" ]; then
  run res://tests/bot_soak.tscn 1800 -- "--episodes=${2:-6}" || code=$?
fi
exit $code
