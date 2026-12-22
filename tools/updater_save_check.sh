#!/usr/bin/env bash
# T521: "Beenden und ersetzen" speichert vor dem Ende. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT; mkdir -p "$D/bin" "$D/ud"; fail=0
printf '#!/bin/bash\necho "$*" >> "%s/open.log"\n' "$D" > "$D/bin/xdg-open"; chmod 755 "$D/bin/xdg-open"
for t in 1 2; do
  out=$(PATH=$D/bin:$PATH XDG_DATA_HOME=$D/ud PW_TEIL=$t PW_UPDATE_PLATFORM=mac PW_UPDATE_URL=http://127.0.0.1:9/latest.json PW_UPDATE_TARGET="$D/ProcWorld.app/Contents/MacOS/ProcWorld" \
    timeout 450 xvfb-run -a -s "-screen 0 1280x720x24" 9>&- godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/updater_save_check.gd 2>&1); rc=$?
  echo "== Teil $t"; grep -E "CHECK|INFO|SCRIPT ERROR|Parse Error" <<<"$out"
  { [ $rc -eq 0 ] && ! grep -qE "FAIL|SCRIPT ERROR|Parse Error" <<<"$out"; } || { echo "Teil $t Exit $rc"; fail=1; }
  [ $t = 2 ] || { grep -q "ProcWorld-Update.command" "$D/open.log" 2>/dev/null && echo "CHECK das Ersetzungs-Skript wurde gestartet: OK" || { echo "CHECK das Ersetzungs-Skript wurde gestartet: FAIL"; fail=1; }; }
done
[ $fail -eq 0 ] && echo "UPDATER-SAVE OK" || { echo "UPDATER-SAVE ROT"; exit 1; }
