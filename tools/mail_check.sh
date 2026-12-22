#!/usr/bin/env bash
# T500: Briefmoewe mit Empfaengerliste, 250 Zeichen und wartenden Briefen am echten Hub (eigener Hub auf 127.0.0.1:18873, Wegwerf-Daten).
# Teil 1 schreibt, dann Hub-Neustart und sieben Briefe an Anna in Abwesenheit, Teil 2 (1024x768) holt sie ab. SRV=<Pfad> waehlt den Hub. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRV=${SRV:-/root/Projekte/procworld-server}
PORT=${PORT:-18873}
export GODOT_SILENCE_ROOT_WARNING=1 PYTHONDONTWRITEBYTECODE=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9
D=$(mktemp -d); mkdir -p "$D/data" "$D/ua"; fail=0
trap 'kill ${HUBPID:-} 2>/dev/null' EXIT
hub() { PW_BIND=127.0.0.1 PW_HUB_PORT=$PORT PW_DATA=$D/data WORLD_testwelt=test python3 "$SRV/hub.py" 2>>"$D/hub.log" 9>&- & HUBPID=$!; sleep 1; }
teil() {
  local out rc
  out=$(XDG_DATA_HOME=$D/ua PW_TEIL=$1 PW_PORT=$PORT timeout "${RENDER_TIMEOUT:-1500}" xvfb-run -a -s "-screen 0 $2x24" 9>&- \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution "$2" \
    --script res://tools/mail_check.gd -- --seed 1337 --hub 127.0.0.1:$PORT --join-welt testwelt --join-pw test --join-name Anna 2>&1); rc=$?
  echo "== Teil $1 ($2)"; grep -E "CHECK|INFO|SCRIPT ERROR|Parse Error|MAIL-TEIL" <<<"$out"
  grep -qE "SCRIPT ERROR|Parse Error" <<<"$out" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; fail=1; }
  { [ "$rc" -eq 0 ] && ! grep -q "FAIL" <<<"$out"; } || { echo "Teil $1 Exit $rc"; fail=1; }
}
hub
teil 1 1280x720
kill "$HUBPID"; wait "$HUBPID" 2>/dev/null
hub
python3 - "$SRV" "$PORT" <<'PY' || fail=1
import sys, time
sys.path.insert(0, sys.argv[1] + "/tools")
from hub_test import C
ok = 0
for i in range(1, 8):
    c = C("127.0.0.1", int(sys.argv[2]))
    c.send(t="join", name="S%d" % i, pid="%08d" % i, welt="testwelt", passwort="test")
    boxes = (c.of("welcome", 5.0) or {}).get("mailboxes") or []
    to = next((b["by"] for b in boxes if b["name"] == "Anna"), None)
    c.send(t="mail", text="Brief %d" % i, to=to)
    ok += c.of("mail_sent", 2.0) is not None
    c.close()
print("CHECK sieben Briefe an Anna in Abwesenheit angenommen: %d %s" % (ok, "OK" if ok == 7 else "FAIL"))
sys.exit(0 if ok == 7 else 1)
PY
teil 2 1024x768
kill "$HUBPID"; wait "$HUBPID" 2>/dev/null; HUBPID=
python3 - "$D/data" <<'PY' || fail=1
import json, sys
from pathlib import Path
f = next(Path(sys.argv[1]).rglob("save.json"), None)
mail = json.loads(f.read_text(encoding="utf-8")).get("mail", {}) if f else {}
rest = [m["text"] for by, l in mail.items() if by.startswith("Anna#") for m in l]
ok = rest == ["Brief 6", "Brief 7"]
print("CHECK zwei Briefe warten weiter im Weltstand: %s %s" % (rest, "OK" if ok else "FAIL"))
sys.exit(0 if ok else 1)
PY
grep -q Traceback "$D/hub.log" && { echo "Traceback im Hub-Log"; tail -20 "$D/hub.log"; fail=1; }
[ "$fail" -eq 0 ] || { echo "MAIL ROT"; exit 1; }
echo "MAIL OK"
