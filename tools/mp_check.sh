#!/usr/bin/env bash
# T110/T111: Hub + zwei headless Clients (A baut/laeuft, B beobachtet/schreibt) + zwei Hilfsspieler, Ende-zu-Ende.
# Eigener Hub auf 127.0.0.1:18766 mit Wegwerf-Daten (Welt testwelt, Passwort test); Client-Daten in Wegwerf-Ordnern (XDG_DATA_HOME),
# der echte Einzelspieler-Stand bleibt unberuehrt. Exit 1 bei Fehler, Abbruch nach 115 s.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18766}
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); S=$D/sync; mkdir -p "$S" "$D/data" "$D/ua" "$D/ub"
START=$(date +%s); PIDS=()
cleanup() { for p in "${PIDS[@]}" ${HUBPID:-} ${PROXYPID:-}; do kill "$p" 2>/dev/null; done; }
trap cleanup EXIT
fail() { echo "MP FEHLER: $1"; for f in a b; do echo "--- Client $f (Auszug)"; grep -E 'CHECK|SCRIPT ERROR|Parse Error|FEHLER' "$D/$f.log" | tail -25; done; tail -8 "$D/hub.log"; exit 1; }
wait_mark() { local n=$1 lim=${2:-60}; while [ ! -e "$S/$n" ]; do sleep 0.2; [ $(( $(date +%s) - START )) -gt 115 ] && fail "Zeitueberschreitung (115 s) bei $n"; done; }
start_hub() { PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" & HUBPID=$!; sleep 0.8; }
client() { # rolle name datadir; A laeuft ohne Bildschirm (headless), B mit Bild (Render 85)
  local run=(xvfb-run -a -s "-screen 0 960x540x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 960x540)
  [ "$1" = a ] && run=(godot --headless --path . --audio-driver Dummy)
  LP_NUM_THREADS=3 XDG_DATA_HOME=$2 timeout 110 "${run[@]}" \
    --script res://tools/mp_check.gd -- --seed 1337 --role "$1" --hub $HUBADDR --join-welt testwelt --join-pw test --join-name "$3" --sync "$S" > "$D/$1.log" 2>&1 &
  PIDS+=($!); }

HUBADDR=127.0.0.1:$PORT
if [ "${TLS:-0}" = 1 ]; then   # T129: Clients A und B sprechen TLS ueber einen Terminator (wie der Funnel); Zertifikat fuer den Funnel-Namen, eigene CA nur hier
  TP=$((PORT+1))
  openssl req -x509 -newkey rsa:2048 -nodes -days 2 -keyout "$D/ca.key" -out "$D/ca.pem" -subj "/CN=procworld-test-ca" -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign" >/dev/null 2>&1
  openssl req -newkey rsa:2048 -nodes -keyout "$D/srv.key" -out "$D/srv.csr" -subj "/CN=hermes-server.tail471c97.ts.net" >/dev/null 2>&1
  printf 'subjectAltName=DNS:hermes-server.tail471c97.ts.net\nbasicConstraints=CA:FALSE\nextendedKeyUsage=serverAuth\n' > "$D/ext.cnf"
  openssl x509 -req -in "$D/srv.csr" -CA "$D/ca.pem" -CAkey "$D/ca.key" -CAcreateserial -days 2 -extfile "$D/ext.cnf" -out "$D/srv.pem" >/dev/null 2>&1
  python3 tools/tls_proxy.py $TP $PORT "$D/srv.pem" "$D/srv.key" 2>>"$D/proxy.log" & PROXYPID=$!
  export PROCWORLD_TLS_CA="$D/ca.pem"
  HUBADDR=tls://127.0.0.1:$TP
fi
start_hub
client a "$D/ua" Anna
client b "$D/ub" Ben
wait_mark a_pos   # Welt existiert im Hub erst, wenn der erste Client beigetreten ist
python3 "$SRV/tools/hub_bot.py" 127.0.0.1:$PORT testwelt test Cleo --pos-file "$S/a_pos" 3 0 --lat-file "$S/a_module" --chat "Hallo, ich bin Cleo" --hold 100 > "$D/cleo.log" 2>&1 & PIDS+=($!)
wait_mark b_phase1
# Hub faellt aus (sauber, speichert dabei)
kill -TERM $HUBPID; wait $HUBPID 2>/dev/null; HUBPID=
python3 -c "import time;print(int(time.time()*1000))" > "$S/hub_killed"
wait_mark b_offline
start_hub
python3 "$SRV/tools/hub_bot.py" 127.0.0.1:$PORT testwelt test Zoe --place floor 500 5 500 0 --hold 1 > "$D/zoe.log" 2>&1 || fail "Zoe: $(cat "$D/zoe.log")"
touch "$S/hub_back"
wait_mark b_done; wait_mark a_quit
touch "$S/all_done"
RC=0
for i in 0 1; do wait "${PIDS[$i]}" || RC=1; done
kill -TERM $HUBPID; wait $HUBPID 2>/dev/null; HUBPID=
cat "$D/a.log" "$D/b.log" | grep -E "^CHECK|^METRIC|^RENDER|SCRIPT ERROR|Parse Error" | cut -c1-230
LAT=$(sed -n 's/^LATENCY_MS //p' "$D/cleo.log" | head -1)
if [ -n "$LAT" ]; then
  echo "METRIC modul_latenz_netz_ms $LAT"; python3 -c "import sys;ok=float('$LAT')<=300;print('CHECK [cleo] Modul erscheint innerhalb 300 ms (Anfrage bis Ankunft, ohne Bild) %s %s ms'%('OK' if ok else 'FAIL','$LAT'));sys.exit(0 if ok else 1)" || RC=1
else echo "CHECK [cleo] Latenzmessung FAIL keine Messung"; RC=1; fi
BAD=$(cat "$D/a.log" "$D/b.log" | grep -cE "FAIL|SCRIPT ERROR|Parse Error")
# Spielstand auf der Platte
python3 - "$D/data/testwelt/save.json" <<'PY' || RC=1
import json, sys
d = json.load(open(sys.argv[1]))
mods = d["builder"]["pieces"]
by = sorted(m.get("by", "").split("#")[0] for m in mods)
ok = "Anna" in by and "Zoe" in by and all(k in d for k in ["seed", "gen", "player", "hour", "inventory", "builder"])
print("CHECK [platte] save.json mit Modulen von Anna und Zoe, Stufe-1-Format %s %s" % ("OK" if ok else "FAIL", by))
sys.exit(0 if ok else 1)
PY
N=$(( $(cat "$D/a.log" "$D/b.log" | grep -c "^METRIC") + ${LAT:+1} ))
[ "$RC" -eq 0 ] && [ "$BAD" -eq 0 ] || fail "Pruefungen rot (Exit $RC, $BAD rote Zeilen)"
echo "MP OK  ($N Messwerte, $(( $(date +%s) - START )) s)"
