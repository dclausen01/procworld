#!/usr/bin/env bash
# T256: weicheres Licht (Schattenkontrast, Bildhelligkeit, Sparsam ohne Glow). Render unter Xvfb.
# LICHT_ALT=1 = Gegenprobe (beide Bilder mit dem Licht vor T256, muss rot sein).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out_dir="${1:-$(mktemp -d)}"
extra=""
[ "${LICHT_ALT:-0}" = "1" ] && extra="--licht-alt"
out=$(RENDER_ARGS="--only licht $extra" tools/render.sh "$out_dir" 2>&1); rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|SOFT-LIGHT|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
{ [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q "SOFT-LIGHT OK"; } || exit 1
