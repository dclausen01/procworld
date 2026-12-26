#!/usr/bin/env bash
# T509: Ponys bleiben, wo und wie sie sind. Teile: welt10 | reise | koop (echter Hub auf 127.0.0.1:18774, Bens Leitung laeuft ueber 18775 und laesst sich
# trennen; Wegwerf-Daten). Aufruf: tools/pony_stay_check.sh [welt10] [reise] [koop]. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18774}; LINE=$((PORT + 1))
export GODOT_SILENCE_ROOT_WARNING=1
[ "${PW_NO_IMPORT:-0}" = 1 ] || godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua" "$D/sync"
PIDS=; RC=0
trap 'kill $PIDS 2>/dev/null; wait $PIDS 2>/dev/null; rm -rf "$D"' EXIT
for part in ${*:-welt10 reise koop}; do
  extra=("--$part")
  if [ "$part" = koop ]; then
    PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" 9>&- & PIDS="$PIDS $!"
    python3 - "$PORT" "$LINE" "$D/sync/cut" 9>&- <<'PY' & PIDS="$PIDS $!"
import os, socket, sys, threading, time
port, line, cut = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
srv = socket.socket(); srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); srv.bind(("127.0.0.1", line)); srv.listen(8)
def pump(a, b):
    try:
        while (d := a.recv(65536)):
            b.sendall(d)
    except OSError:
        pass
    for s in (a, b):
        try: s.shutdown(socket.SHUT_RDWR)
        except OSError: pass
def watch(a, b):
    while not os.path.exists(cut):
        time.sleep(0.05)
    for s in (a, b):
        try: s.shutdown(socket.SHUT_RDWR)
        except OSError: pass
while True:
    c, _ = srv.accept()
    if os.path.exists(cut):
        c.close(); continue
    h = socket.create_connection(("127.0.0.1", port))
    for f, x in ((pump, (c, h)), (pump, (h, c)), (watch, (c, h))):
        threading.Thread(target=f, args=x, daemon=True).start()
PY
    sleep 1
    extra=(--koop --sync "$D/sync" --direkt "127.0.0.1:$PORT" --leitung "127.0.0.1:$LINE" --join-welt testwelt --join-pw test)
  fi
  XDG_DATA_HOME=$D/ua timeout 440 godot --headless --path . --audio-driver Dummy --script res://tools/pony_stay_check.gd -- "${extra[@]}" > "$D/$part.log" 2>&1 9>&-; rc=$?
  echo "== $part"; grep -E "^CHECK|SCRIPT ERROR|Parse Error" -A1 "$D/$part.log" | grep -v '^--' | cut -c1-250
  { [ $rc -eq 0 ] && grep -q "^ENDE" "$D/$part.log" && ! grep -qE "FAIL|SCRIPT ERROR|Parse Error" "$D/$part.log"; } || { RC=1; echo "Exit $rc"; tail -3 "$D/$part.log"; }
done
grep -q Traceback "$D/hub.log" 2>/dev/null && { echo "HUB-TRACEBACK"; tail -5 "$D/hub.log"; RC=1; }
[ $RC -eq 0 ] || { echo "PONY-STAY ROT"; exit 1; }
echo "PONY-STAY OK"
