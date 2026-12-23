#!/usr/bin/env bash
# Validation gate: sound files, import, project check, all tests, the fixtures that prove both can fail,
# and a headless run of the main scene. Any ERROR or WARNING in a log fails.
# Env: GODOT (binary), GODOT_TIMEOUT (seconds for each Godot call, default 300).
set -euo pipefail
cd "$(dirname "$0")/.."

GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
GODOT_TIMEOUT="${GODOT_TIMEOUT:-300}"
LOG_DIR=build/logs
mkdir -p "$LOG_DIR"

fail() {
  echo "FAIL $1 (log: $2)" >&2
  grep -E "ERROR|WARNING|^check_project|^run_tests" "$2" >&2 || true
  exit 1
}

# godot <log> <args...>: macOS has no `timeout`, so perl's alarm kills a stuck run (status 142).
godot() {
  local log="$1" status=0
  shift
  perl -e 'alarm shift @ARGV; exec @ARGV or die "exec failed: $!\n"' "$GODOT_TIMEOUT" "$GODOT" --headless "$@" >"$log" 2>&1 || status=$?
  if [ "$status" -eq 142 ]; then echo "ERROR: timed out after ${GODOT_TIMEOUT}s" >>"$log"; fi
  return "$status"
}

# must_print <what> <log> <pattern>: Godot exits 0 on some script errors, so only the
# explicit success line of a clean log counts.
must_print() {
  if ! grep -q "$3" "$2" || grep -qE "ERROR|WARNING" "$2"; then fail "$1" "$2"; fi
}

# Only a comparison with the lock file: rendering needs lame and ffmpeg, this does not.
python3 tools/audio/make.py --check >"$LOG_DIR/audio.log" 2>&1 || { cat "$LOG_DIR/audio.log" >&2; exit 1; }
must_print "sounds and music" "$LOG_DIR/audio.log" "^audio: OK"

# The project theme needs its font and its picture, so the first import of a fresh copy reports
# them as missing. Only the second one must be clean.
godot "$LOG_DIR/import_first.log" --path game --import || true
godot "$LOG_DIR/import.log" --path game --import || fail import "$LOG_DIR/import.log"
if grep -qE "ERROR|WARNING" "$LOG_DIR/import.log"; then fail import "$LOG_DIR/import.log"; fi

godot "$LOG_DIR/check.log" --path game --script "$PWD/tools/check_project.gd" || true
must_print check_project "$LOG_DIR/check.log" "^check_project: OK"

godot "$LOG_DIR/tests.log" --path game --fixed-fps 60 --script "$PWD/tools/run_tests.gd" || true
must_print run_tests "$LOG_DIR/tests.log" "^run_tests: OK"

# Each project in check_fixtures/ must report exactly the lines (prefixes) in its expected.txt,
# or pass when it has none.
fixtures=0
for dir in tools/check_fixtures/*/; do
  name="$(basename "$dir")"
  log="$LOG_DIR/check_fixture_$name.log"
  godot "$log" --path "$dir" --script "$PWD/tools/check_project.gd" || true
  if [ -f "$dir/expected.txt" ]; then
    while IFS= read -r line; do
      grep -qF "check_project: $line" "$log" || fail "fixture $name did not report: $line" "$log"
    done <"$dir/expected.txt"
    must_print "fixture $name reported something else" "$log" "^check_project: FAILED ($(grep -c . "$dir/expected.txt"))$"
  else
    must_print "fixture $name must pass" "$log" "^check_project: OK"
  fi
  fixtures=$((fixtures + 1))
done

# Each test in test_fixtures/ must fail for the reason on its "# expect:" line. (stderr is
# dropped to hide bash's "Killed" note for the stuck loop; Godot's own output is in the log.)
for file in tools/test_fixtures/test_*.gd; do
  name="$(basename "$file" .gd)"
  log="$LOG_DIR/test_fixture_$name.log"
  status=0
  TEST_TIMEOUT=1 TESTS_DIR="$PWD/tools/test_fixtures" godot "$log" --path game --fixed-fps 60 --script "$PWD/tools/run_tests.gd" -- "$name" 2>/dev/null || status=$?
  reason="$(sed -n 's/^# expect: //p' "$file")"
  if [ "$status" -eq 0 ] || ! grep -q "^run_tests: FAILED" "$log" || ! grep "^run_tests: " "$log" | grep -qF "$reason"; then
    fail "fixture $name must fail with: $reason" "$log"
  fi
  fixtures=$((fixtures + 1))
done

godot "$LOG_DIR/run.log" --path game --fixed-fps 60 --quit-after 120 || fail "main scene" "$LOG_DIR/run.log"
must_print "main scene" "$LOG_DIR/run.log" "^\[Main\] Ready"

echo "$(cat "$LOG_DIR/audio.log")"
echo "$(grep "^check_project: OK" "$LOG_DIR/check.log"); $(grep "^run_tests: OK" "$LOG_DIR/tests.log"); $fixtures negative and control fixtures"
echo "PASS validate"
