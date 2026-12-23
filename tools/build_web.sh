#!/usr/bin/env bash
# Validate, export the web build to build/web/ and smoke-test it in Chrome. A debug export in
# build/web_debug/ gets the same smoke test, because a release export hides script errors.
# Env: GODOT (binary).
set -euo pipefail
cd "$(dirname "$0")/.."

export GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"

tools/validate.sh

# export_web <release|debug> <dir>
export_web() {
  local log="build/logs/export_$1.log"
  rm -rf "$2"
  mkdir -p "$2"
  if ! "$GODOT" --headless --path game "--export-$1" Web "$PWD/$2/index.html" >"$log" 2>&1 || grep -qE "ERROR|WARNING" "$log"; then
    echo "FAIL $1 export (log: $log)" >&2
    grep -E "ERROR|WARNING" "$log" >&2 || true
    exit 1
  fi
  # The licence of the fonts must go with them.
  mkdir "$2/licences"
  cp game/fonts/*.OFL.txt "$2/licences/"
}
export_web release build/web
export_web debug build/web_debug
for file in index.html index.js index.wasm index.pck; do
  [ -s "build/web/$file" ] || { echo "FAIL export has no $file" >&2; exit 1; }
done
# The game reads its data as raw JSON files, so a missing one only shows at run time.
for file in game/data/*.json; do
  grep -qaF "data/$(basename "$file")" build/web/index.pck || { echo "FAIL export has no $file" >&2; exit 1; }
done

[ -d tools/node_modules ] || npm --prefix tools ci --no-audit --no-fund
node tools/smoke_web.mjs build/web_debug build/web
echo "PASS build"
