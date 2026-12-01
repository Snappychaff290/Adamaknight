#!/usr/bin/env bash
# Headless verification: (1) import + compile all scripts, (2) run the main scene for
# 300 frames, (3) run gameplay tests. Fails on any ERROR / WARNING / failed test.
# Override the engine with GODOT=/path/to/godot.
set -u
GODOT="${GODOT:-/mnt/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJ="$ROOT"
if [[ "$GODOT" == *.exe ]] && command -v wslpath >/dev/null; then PROJ="$(wslpath -w "$ROOT")"; fi

status=0
run() {
	local label="$1"; shift
	echo "=== $label"
	local out code
	out="$("$GODOT" --headless --path "$PROJ" "$@" 2>&1)"; code=$?
	echo "$out" | grep -v -E '^(Godot Engine v|$)' | tr -d '\r'
	if [[ $code -ne 0 ]] || echo "$out" | grep -q -E 'ERROR|WARNING|FAIL'; then
		echo "=== $label: FAILED (exit $code)"; status=1
	else
		echo "=== $label: OK"
	fi
}

run "import + compile" --import
run "main menu (120 frames)" --quit-after 120
run "match scene (300 frames)" res://levels/arena.tscn --quit-after 300
run "tests" res://tests/test_projectiles.tscn
exit $status
