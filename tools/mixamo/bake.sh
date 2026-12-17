#!/usr/bin/env bash
# Bakes WARDEN-7's Mixamo motion (docs/mixamo-motion.md):
#   tools/mixamo/bake.sh <mixamo download folder>
# Copies the clips data/mixamo.json lists (file names made safe) and the game model into a scratch Godot
# project, imports them, runs bake_mixamo.gd there and writes the library (data/mixamo.json output) and a
# report (clip lengths, true gait speeds) to tools/mixamo/report.json. Needs godot (4.6+) on PATH and python3.
set -euo pipefail
SRC="${1:?usage: tools/mixamo/bake.sh <mixamo download folder>}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT="${GODOT:-godot}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
MANIFEST="$REPO/data/mixamo.json"
cat > "$WORK/project.godot" <<'PROJ'
config_version=5
[application]
config/name="mixamo_bake"
PROJ
mkdir -p "$WORK/src"
python3 -I - "$MANIFEST" "$SRC" "$WORK/src" <<'PY'
import json, os, shutil, sys
manifest, src, dst = sys.argv[1:4]
m = json.load(open(manifest))
for name, entry in m["clips"].items():
    rel = entry["file"]
    safe = rel.replace(" ", "_").replace("(", "_").replace(")", "_")
    os.makedirs(os.path.dirname(os.path.join(dst, safe)), exist_ok=True)
    shutil.copyfile(os.path.join(src, rel), os.path.join(dst, safe))
PY
MODEL_RES="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["model"])' "$MANIFEST")"
OUT_RES="$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["output"])' "$MANIFEST")"
cp "$REPO/${MODEL_RES#res://}" "$WORK/model.glb"
cp "$REPO/tools/mixamo/bake_mixamo.gd" "$WORK/"
"$GODOT" --headless --path "$WORK" --import >/dev/null 2>&1 || true
"$GODOT" --headless --path "$WORK" --script res://bake_mixamo.gd -- "$MANIFEST" "$WORK/out.tres" "$REPO/tools/mixamo/report.json" res://model.glb
cp "$WORK/out.tres" "$REPO/${OUT_RES#res://}"
ls -l "$REPO/${OUT_RES#res://}"
