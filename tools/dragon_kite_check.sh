#!/usr/bin/env bash
# T510: Flugdrachen beim Speichern im Flug, besiegter Feuerdrache, Auslegen nimmt genau einen. Teile: flug | feuer. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
[ "${PW_NO_IMPORT:-0}" = 1 ] || godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT; RC=0
for part in ${*:-flug feuer}; do
  XDG_DATA_HOME=$D timeout 420 godot --headless --path . --audio-driver Dummy --script res://tools/dragon_kite_check.gd -- "--$part" > "$D/$part.log" 2>&1; rc=$?
  echo "== $part"; grep -E "^CHECK|^INFO|SCRIPT ERROR|Parse Error" -A1 "$D/$part.log" | grep -v '^--' | cut -c1-240
  { [ $rc -eq 0 ] && grep -q "^ENDE" "$D/$part.log" && ! grep -qE "FAIL|SCRIPT ERROR|Parse Error" "$D/$part.log"; } || { RC=1; echo "Exit $rc"; }
done
[ $RC -eq 0 ] || { echo "DRAGON-KITE ROT"; exit 1; }
echo "DRAGON-KITE OK"
