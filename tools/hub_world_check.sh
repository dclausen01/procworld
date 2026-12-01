#!/usr/bin/env bash
# T119: Stufe-1-Client gegen eine Hub-Welt. Eigener HTTP-Dienst + eigener Hub auf denselben Wegwerf-Daten (testwelt/test).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'kill $SP $HP 2>/dev/null' EXIT
PW_BIND=127.0.0.1 PW_PORT=18805 PW_HUB_PORT=18806 PW_DATA=$D WORLD_testwelt=test python3 "$SRV/server.py" 2>"$D/srv.log" & SP=$!
PW_BIND=127.0.0.1 PW_PORT=18805 PW_HUB_PORT=18806 PW_DATA=$D WORLD_testwelt=test python3 "$SRV/hub.py" 2>"$D/hub.log" & HP=$!
sleep 1.2
XDG_DATA_HOME=$D/u out=$(timeout 100 godot --headless --path . --audio-driver Dummy --script res://tools/hub_world_check.gd -- --url http://127.0.0.1:18805 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" && echo "HUB-WELT OK" || { echo "HUB-WELT ROT (Exit $rc)"; exit 1; }
