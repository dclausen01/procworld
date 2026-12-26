#!/usr/bin/env bash
# T552: Rauchzeichen: allein, im Koop ueber den echten Hub (127.0.0.1, Wegwerf-Daten) und mit einem Hub ohne `smoke` (ALT_SRV). Exit 1 bei FAIL.
# Argument: allein | koop | althub (Vorgabe alle).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export SRV=${SRV:-/root/Projekte/procworld-server}
export PW_PORT=${PORT:-18874}
export GODOT_SILENCE_ROOT_WARNING=1 PYTHONDONTWRITEBYTECODE=1
mkdir -p renders
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'kill ${HUBPID:-} 2>/dev/null; rm -rf "$D"' EXIT
bad=0
for T in ${@:-allein koop althub}; do
  mkdir -p "$D/$T/data"; export PW_BOT_LOG=$D/$T/bot.log
  args=()
  if [ "$T" != allein ]; then
    hub=$SRV/hub.py
    if [ "$T" = althub ]; then   # derselbe Hub ohne den Zweig `smoke`
      cp "$SRV"/*.py "$SRV"/*.json "$D/$T/" 2>/dev/null; hub=$D/$T/hub.py
      sed -i 's/elif t == "smoke":/elif t == "gibt es nicht":/' "$hub"
    fi
    PW_BIND=127.0.0.1 PW_HUB_PORT=$PW_PORT PW_DATA=$D/$T/data WORLD_testwelt=test python3 "$hub" 2>>"$D/$T/hub.log" & HUBPID=$!
    sleep 0.8
    args=(--seed 1337 --hub 127.0.0.1:$PW_PORT --join-welt testwelt --join-pw test)
    [ "$T" = althub ] && args+=(--althub)
  fi
  out=$(XDG_DATA_HOME=$D/$T timeout 1260 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 \
    --script res://tools/smoke_signal_check.gd -- ${args[@]+"${args[@]}"} 2>&1); rc=$?
  [ -n "${HUBPID:-}" ] && { kill "$HUBPID" 2>/dev/null; wait "$HUBPID" 2>/dev/null; HUBPID=; }
  echo "== $T"; printf '%s\n' "$out" | grep -E "^(CHECK|METRIC|RAUCHZEICHEN)|SCRIPT ERROR|Parse Error"
  grep -q Traceback "$D/$T/hub.log" 2>/dev/null && { echo "Traceback im Hub"; bad=1; }
  { [ $rc -eq 0 ] && printf '%s\n' "$out" | grep -q "^RAUCHZEICHEN OK" && ! printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; } || { echo "RAUCHZEICHEN ROT ($T, Exit $rc)"; bad=1; }
done
[ $bad -eq 0 ] || exit 1
echo "RAUCHZEICHEN OK"
