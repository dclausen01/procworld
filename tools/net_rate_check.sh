#!/usr/bin/env bash
# T113: Netz-Lesen bei 5 fps. Eigener Hub auf 127.0.0.1:18767 (Wegwerf-Daten, testwelt/test), ein Client ohne Bildschirm mit 5 fps,
# ein Hilfsspieler schickt 20 Module und 20 Chatzeilen. Exit 1 bei Fehler.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}; PORT=${PORT:-18767}; N=${N:-20}
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); S=$D/sync; mkdir -p "$S" "$D/data" "$D/u"
trap 'kill $HP $BP 2>/dev/null' EXIT
PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>"$D/hub.log" & HP=$!
sleep 0.8
# Die Welt muss im Hub existieren: erst Client starten (legt sie an), dann den Hilfsspieler
XDG_DATA_HOME=$D/u timeout 100 godot --headless --path . --audio-driver Dummy --script res://tools/net_rate_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT \
  --join-welt testwelt --join-pw test --join-name Client --sync "$S" --count $N > "$D/c.log" 2>&1 & CP=$!
for i in $(seq 1 300); do [ -e "$S/client_ready" ] && break; sleep 0.2; done
[ -e "$S/client_ready" ] || { echo "Client nicht bereit"; tail -5 "$D/c.log"; exit 1; }
touch "$S/go"
python3 "$SRV/tools/hub_bot.py" 127.0.0.1:$PORT testwelt test Burst --burst $N --gap 0.15 --go-file "$S/go" --sent-file "$S/sent.txt" > "$D/bot.log" 2>&1 & BP=$!
wait $BP; touch "$S/burst_done"
wait $CP; RC=$?
grep -E "^CHECK|^METRIC|^INFO|SCRIPT ERROR|Parse Error|ALLES OK|FEHLER" "$D/c.log" | cut -c1-220
[ $RC -eq 0 ] && ! grep -q FAIL "$D/c.log" && echo "NETZ-RATE OK" || { echo "NETZ-RATE ROT (Exit $RC)"; exit 1; }
