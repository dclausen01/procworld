#!/usr/bin/env bash
# T511: Bambus-Rezepte im Tab-Fenster, Bambus bei vollem Holz (allein), Textfelder gegen K/J/N/H/Esc (hub: echter Hub auf 127.0.0.1, Wegwerf-Daten).
# Ohne Bild (kopflos). Argument: allein | hub (Vorgabe beide). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export SRV=${SRV:-/root/Projekte/procworld-server}
export GODOT_SILENCE_ROOT_WARNING=1 PYTHONDONTWRITEBYTECODE=1
P=${PORT:-18911}
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"' EXIT
bad=0
for T in ${@:-allein hub}; do
  mkdir -p "$D/$T/data"; args=()
  if [ "$T" = hub ]; then
    PW_BIND=127.0.0.1 PW_HUB_PORT=$P PW_DATA=$D/$T/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/$T/hub.log" & HUBPID=$!
    sleep 0.8
    args=(--seed 1337 --hub 127.0.0.1:$P --join-welt testwelt --join-pw test)
  fi
  out=$(XDG_DATA_HOME=$D/$T timeout 450 godot --headless --path . --resolution 1280x720 --script res://tools/text_field_check.gd -- ${args[@]+"${args[@]}"} 2>&1); rc=$?
  [ -n "${HUBPID:-}" ] && { kill "$HUBPID" 2>/dev/null; wait "$HUBPID" 2>/dev/null; HUBPID=; }
  echo "== $T"; printf '%s\n' "$out" | grep -E "^(CHECK|METRIC|TEXTFELD)|SCRIPT ERROR|Parse Error"
  { [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q "^TEXTFELD OK" && ! printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; } || { echo "TEXTFELD ROT ($T, Exit $rc)"; bad=1; }
done
[ $bad -eq 0 ] || exit 1
echo "TEXTFELD OK"
