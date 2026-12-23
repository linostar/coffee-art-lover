#!/usr/bin/env bash
# Imports and exports the spike to spike/build/web. Fails on any engine error or warning.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
mkdir -p build/web && touch build/.gdignore
"$GODOT" --headless --path . --import >build/import.log 2>&1
"$GODOT" --headless --path . --export-release Web "$PWD/build/web/index.html" >build/export.log 2>&1
if grep -E "ERROR|WARNING" build/import.log build/export.log; then echo "FAIL export" >&2; exit 1; fi
echo "PASS export"
