#!/usr/bin/env bash
# Runs the store-screenshot scenes on a connected device and saves a
# screencap whenever the test prints STORE_SHOT:<name>.
set -uo pipefail
cd "$(dirname "$0")/.."
DEV=${1:-emulator-5554}; OUT=build/store_shots; mkdir -p "$OUT"
LOG=$(mktemp)
flutter test integration_test/store_screenshots_test.dart -d "$DEV" > "$LOG" 2>&1 &
PID=$!
seen=""
while kill -0 $PID 2>/dev/null; do
  for name in $(grep -o 'STORE_SHOT:[A-Za-z0-9_]*' "$LOG" | cut -d: -f2); do
    case " $seen " in *" $name "*) continue;; esac
    sleep 0.6; adb -s "$DEV" exec-out screencap -p > "$OUT/$name.png"; seen="$seen $name"; echo "captured $name"
  done
  sleep 0.3
done
tail -3 "$LOG"
