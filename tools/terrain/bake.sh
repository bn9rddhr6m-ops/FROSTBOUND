#!/usr/bin/env bash
# Bakes a region's terrain into resources/regions/<id>_terrain.res.
# Usage: GODOT=/path/to/godot tools/terrain/bake.sh [region_id]
# Needs python3 with numpy and scipy (pip install numpy scipy).
set -euo pipefail
cd "$(dirname "$0")/../.."
REGION="${1:-coastal_shelf}"
GODOT="${GODOT:-godot}"
PYTHON="${PYTHON:-python3}"
OUT="$(mktemp -d)"
"$GODOT" --headless --path . -s res://tools/terrain/export_layout.gd -- "$REGION" "$OUT/layout.json"
"$PYTHON" tools/terrain/bake_region.py "$OUT/layout.json" "$OUT"
"$GODOT" --headless --path . -s res://tools/terrain/import_bake.gd -- "$REGION" "$OUT"
rm -rf "$OUT"
