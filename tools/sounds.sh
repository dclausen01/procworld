#!/usr/bin/env bash
# Schreibt die Klaenge als WAV nach renders/sounds/ (zum Anhoeren auf dem Mac).
set -euo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . --script res://tools/sounds.gd 2>&1 | grep -E "WAV|ERROR|SCRIPT" | grep -v "still in use"
ls -l renders/sounds | head -30
