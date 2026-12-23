#!/usr/bin/env bash
# Bakes the pictures of game/art/. Usage: tools/paint/paint.sh [name ...]
#   or: tools/paint/paint.sh --places
# A name also takes all pictures that start with it. Without a name: all pictures.
# --places paints nothing: it only writes game/data/pictures.json. Each bake writes it too.
# It opens a small window, because the painter needs the GPU. Env: GODOT (binary).
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
done_line="^baked"
headless=""
if [ "${1:-}" = "--places" ]; then done_line="^places of"; headless="--headless"; fi
# shellcheck disable=SC2086 # empty = no argument
"$GODOT" $headless --path . -- "$@" 2>&1 | tee "$log" | grep -E "^baked|^places|ERROR|WARNING|error" || true
if ! grep -q "$done_line" "$log" || grep -qE "ERROR|WARNING" "$log"; then echo "FAIL paint" >&2; exit 1; fi
