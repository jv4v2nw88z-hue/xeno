#!/usr/bin/env bash
# Runs every test scene in scenes/tests/ headless and reports failures (Linux/macOS twin of
# run_tests.ps1, same rules). Usage: tools/run_tests.sh [-j N] [test_name ...]
# Godot: $GODOT, else godot_console / godot4 / godot on PATH.
# Exit code: number of failed scenes (0 = all passed).
# A scene fails if any check fails, if it does not finish, or if Godot prints an error or warning.
set -u
cd "$(dirname "$0")/.."
JOBS=1
if [ "${1:-}" = "-j" ]; then JOBS="$2"; shift 2; fi
GODOT="${GODOT:-}"
if [ -z "$GODOT" ]; then
  for n in godot_console godot4 godot; do
    if command -v "$n" >/dev/null 2>&1; then GODOT="$(command -v "$n")"; break; fi
  done
fi
if [ -z "$GODOT" ]; then echo "Godot not found. Set \$GODOT or put godot on PATH."; exit 100; fi
export GODOT

echo "Importing project (builds .godot/ and the class_name cache)..."
"$GODOT" --headless --path . --import >/dev/null 2>&1

if [ $# -gt 0 ]; then
  scenes=$(for t in "$@"; do echo "scenes/tests/$t.tscn"; done)
else
  # Scenes that need a real GPU and window are not part of the headless suite.
  scenes=$(ls scenes/tests/test_*.tscn | grep -v '/test_stress.tscn$')
fi
logdir=$(mktemp -d)
run_one() {
  scene="$1"; logdir="$2"; name=$(basename "$scene" .tscn)
  "$GODOT" --headless --path . --fixed-fps 60 --quit-after 3600 "res://$scene" >"$logdir/$name.log" 2>&1
  code=$?
  problems=$(grep -cE "SCRIPT ERROR|^ERROR:|^WARNING:|Parse Error|Failed to load" "$logdir/$name.log")
  finished=$(grep -cE "^RESULT " "$logdir/$name.log")
  if [ $code -ne 0 ] || [ "$problems" -gt 0 ] || [ "$finished" -eq 0 ]; then
    echo "FAILED $name (exit $code, $problems errors/warnings, finished: $finished)"
    echo FAIL > "$logdir/$name.status"
  else
    echo "ok     $name"
  fi
}
export -f run_one
echo "$scenes" | xargs -P "$JOBS" -I{} bash -c 'run_one "$@"' _ {} "$logdir"
total=$(echo "$scenes" | wc -l)
failed=$(ls "$logdir"/*.status 2>/dev/null | wc -l)
for f in "$logdir"/*.status; do
  [ -e "$f" ] || continue
  n=$(basename "$f" .status)
  echo; echo "=== $n ==="; grep -E "FAIL|SCRIPT ERROR|ERROR|WARNING|Parse Error|RESULT|at:" "$logdir/$n.log" | head -40
done
echo; echo "$((total - failed)) of $total test scenes passed. Logs: $logdir"
exit "$failed"
