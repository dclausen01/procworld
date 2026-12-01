#!/usr/bin/env bash
# T123: Hub nimmt an, antwortet nicht -> Client verbindet nach OFFLINE_MS erneut. Zaehlt auch serverseitig. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
PORT=${PORT:-18790}
D=$(mktemp -d)
python3 - "$PORT" "$D/count" <<'PY' &
import socket, sys, threading
port, cf = int(sys.argv[1]), sys.argv[2]
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); s.bind(("127.0.0.1", port)); s.listen(8)
n = 0; keep = []
while True:
    c, _ = s.accept(); keep.append(c); n += 1   # annehmen, nie antworten
    open(cf, "w").write(str(n))
PY
SPID=$!
trap 'kill $SPID 2>/dev/null' EXIT
sleep 0.5
out=$(timeout 60 godot --headless --path . --script res://tools/hub_silent_check.gd -- --port "$PORT" 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|SCRIPT ERROR|Parse Error"
N=$(cat "$D/count" 2>/dev/null || echo 0)
echo "METRIC verbindungen_serverseitig $N"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$N" -ge 3 ] && [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q FAIL || { echo "HUB-SILENT ROT (Exit $rc, Server sah $N Verbindungen)"; exit 1; }
echo "HUB-SILENT OK"
