#!/usr/bin/env bash
# Rebuilds every character, weapon, device and prop model: Blender (or the bpy package) writes GLBs
# to a temp folder, then Godot turns them into text scenes under assets/models/.
# Usage: tools/build_models.sh [--render]   (BLENDER=path/to/blender, else blender on PATH, else
# $BPY_PYTHON, a Python with the bpy 5.3 package; GODOT as for run_tests.sh)
set -eu
cd "$(dirname "$0")/.."
out=$(mktemp -d)
gen=tools/blender/build_character_models.py
if [ -n "${BLENDER:-}" ] || command -v blender >/dev/null 2>&1; then
  "${BLENDER:-blender}" --background --python "$gen" -- --out "$out" "$@"
else
  "${BPY_PYTHON:-python3}" "$gen" --out "$out" "$@"
fi
GODOT="${GODOT:-$(command -v godot_console || command -v godot4 || command -v godot)}"
"$GODOT" --headless --path . --script res://tools/godot/glb_to_scene.gd -- "$out"
echo "GLBs and previews: $out"
