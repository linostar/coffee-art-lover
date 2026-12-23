#!/usr/bin/env bash
# Bakes the pictures of game/art/. Usage: tools/paint/paint.sh [name ...]
# A name also takes all pictures that start with it. Without a name: all pictures.
# It opens a small window, because the painter needs the GPU. Env: GODOT (binary).
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
"$GODOT" --path . -- "$@" 2>&1 | tee "$log" | grep -E "^baked|ERROR|WARNING|error" || true
if ! grep -q "^baked" "$log" || grep -qE "ERROR|WARNING" "$log"; then echo "FAIL paint" >&2; exit 1; fi
