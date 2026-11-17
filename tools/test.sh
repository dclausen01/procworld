#!/usr/bin/env bash
# Kopflose Selbsttests. Exit-Code 1, wenn ein Test rot ist.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$here"

export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . --script res://tests/run_tests.gd
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "TESTS ROT (Exit $rc)"
fi
exit "$rc"
