#!/usr/bin/env bash
# Bildpruefkette (eigene Kette neben tools/test.sh; test.sh bleibt der schnelle Headless-Gate je Abnahme).
# Faehrt nacheinander menu_groups_check, field_look_check, updater_progress_check, world_delete_check, body_check (T447), updater_mac_check (T430), je mit eigenem Timeout
# (Standard 600 s, CHECK_TIMEOUT=<s>), und gibt je Check EINE Zeile aus: "<name>  OK|ROT  <Sekunden> s". Gesamt-Exit 1 bei irgendeinem Rot.
# Render-Sperre: haelt ein anderer Lauf sie (PW_RENDER_LOCK, Standard $TMPDIR/procworld-render.lock), bricht die Kette mit klarer Zeile
# ab (Exit 2) - es startet kein zweites Godot. Die Kette haelt die Sperre nicht selbst; jeder Check nimmt sie wie gewohnt.
# Aufruf: tools/img_checks.sh [name ...]   (ohne Namen: alle fuenf; Namen ohne "_check", z. B. menu_groups)
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
lock="${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
exec 8>"$lock"
if ! flock -n 8; then
  echo "ABBRUCH: Render-Sperre $lock wird von einem anderen Lauf gehalten - kein zweites Godot, Kette nicht gestartet"
  exit 2
fi
flock -u 8   # Pruefung nur auf Verfuegbarkeit; die Checks nehmen die Sperre selbst
exec 8>&-
all=(menu_groups field_look updater_progress world_delete body updater_mac ego_hands)
list=("$@"); [ ${#list[@]} -eq 0 ] && list=("${all[@]}")
tmo=${CHECK_TIMEOUT:-600}
bad=0
for n in "${list[@]}"; do
  s=$(date +%s)
  log=$(mktemp "${TMPDIR:-/tmp}/img_checks.XXXXXX")
  timeout "$tmo" "tools/${n}_check.sh" >"$log" 2>&1
  rc=$?
  t=$(( $(date +%s) - s ))
  if [ "$rc" -eq 0 ]; then
    printf '%-18s OK   %4d s\n' "$n" "$t"
  else
    why="rc=$rc"; [ "$rc" -eq 124 ] && why="Timeout ${tmo} s"
    printf '%-18s ROT  %4d s  (%s; Log %s)\n' "$n" "$t" "$why" "$log"
    bad=1
    continue
  fi
  rm -f "$log"
done
exit $bad
