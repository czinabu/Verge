#!/usr/bin/env bash
# Runs a Blender tool headless through the `bpy` module (Blender as a Python
# library), installed once into tools/blender/.bpy (ignored by git).
#   tools/blender/run.sh tools/blender/render_clips.py -- --clips Sword_Light_A --out /tmp/out
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
lib="${VERGE_BPY:-$here/.bpy}"
if ! PYTHONPATH="$lib" python3 -c "import bpy" 2>/dev/null; then
	echo "Installing Blender (bpy $(cat "$here/BPY_VERSION")) into $lib ..." >&2
	python3 -m pip install --quiet --target "$lib" "bpy==$(cat "$here/BPY_VERSION")"
fi
cd "$here/../.."
PYTHONPATH="$lib" exec python3 "$@"
