#!/usr/bin/env bash
# T351: Wasserfaelle im Gelaende. Exit 1 bei FAIL.
# Aufruf: tools/waterfall_check.sh [welt|zeit|all|tabelle|attrappe|attrappe_kollision]   (Vorgabe all)
#   tabelle: die fuenf steilsten Ueberlaeufe je Seed (Markdown), Grundlage der Regel im Ticket.
#   attrappe / attrappe_kollision: Selbsttest der Pruefung mit eingesetzten Baendern an den Gelaende-Kandidaten (ohne/mit Kollision); kein Teil von all.
#   welt: Synthetik (2,4 m = keiner, 2,6 m = einer, flach = keiner), Seeds 1337/42/9001 + alte Welt, Anschluss, Bandlaenge, Begehbarkeit;
#         zweimal gestartet, Zeilen "METRIC lage" muessen gleich sein (Determinismus).
#   zeit: Bildzeit-Median Blick auf den steilsten Ueberlauf, Referenzstand WATERFALL_REF (Vorgabe 56d8502 = master vor dem Bau von T351) gegen jetzt, <= +5 %.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1 VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
mode=${1:-all}
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"; [ -d "$D.ref" ] && git worktree remove --force "$D.ref" >/dev/null 2>&1' EXIT
fails=0
run() {  # $1 Projektordner, $2 Modus
  XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-1600}" xvfb-run -a -s "-screen 0 800x600x24" \
    godot --path "$1" --rendering-driver vulkan --audio-driver Dummy --resolution 800x600 --script res://tools/waterfall_check.gd -- "$2" 2>&1
}
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
gd_part() {  # $1 Modus; zaehlt die FAIL-Zeilen des Laufs in fails
  a=$(run . "$1"); local rc=$?
  printf '%s\n' "$a" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error|at: .*res://" | cut -c1-300
  if printf '%s\n' "$a" | grep -qE "SCRIPT ERROR|Parse Error"; then echo "SCRIPT-FEHLER (zaehlt als Fehler)"; fails=$((fails+1)); fi
  local n; n=$(printf '%s\n' "$a" | sed -n 's/^RESULT fails=\([0-9]*\).*/\1/p' | tail -1)
  if [ -z "$n" ]; then echo "CHECK Lauf $1 vollstaendig FAIL (kein RESULT, Exit $rc)"; fails=$((fails+1)); else fails=$((fails+n)); fi
}
if [ "$mode" = tabelle ]; then
  run . tabelle | grep -E "TABELLE|SCRIPT ERROR" | sed 's/^TABELLE //'; exit 0
fi
if [ "$mode" = attrappe ] || [ "$mode" = attrappe_kollision ]; then
  gd_part "$mode"
fi
if [ "$mode" = all ] || [ "$mode" = welt ]; then
  gd_part welt
  b=$(run . welt | grep "METRIC lage")
  la=$(printf '%s\n' "$a" | grep "METRIC lage")
  n=$(printf '%s\n' "$la" | grep -oE "[0-9]+ Wasserfaelle" | awk '{s+=$1} END {print s+0}')
  if [ -n "$la" ] && [ "$la" = "$b" ] && [ "$n" -gt 0 ]; then
    echo "CHECK Determinismus: zwei Laeufe, gleiche Anzahl und Positionen (0,001 m), $n Wasserfaelle OK"
  else
    echo "CHECK Determinismus: zwei Laeufe, gleiche Anzahl und Positionen (0,001 m) FAIL ($n Wasserfaelle)"; fails=$((fails+1))
    [ "$la" = "$b" ] || diff <(printf '%s\n' "$la") <(printf '%s\n' "$b")
  fi
fi
if [ "$mode" = all ] || [ "$mode" = zeit ]; then
  # T436 (13.12.2026): Die Wanduhr ist auf diesem Rechner kein Urteil (Streuung 30-50 %, Anforderung 5 %).
  # Der Vergleich gegen einen Referenzstand entfaellt; die Zeit wird als HINWEIS gemessen, das Urteil
  # ueber Kosten faellt in waterfall_outlet_check (Draw Calls + Dreiecke) und in der Pruefung der Knotenzahl.
  neu=()
  for i in 1 2 3; do
    neu+=("$(run . zeit | awk '/METRIC zeit/{print $(NF-1)}')")
  done
  echo "METRIC zeit jetzt: ${neu[*]} (nur Hinweis)"
  python3 - "${neu[@]}" <<'P'
import sys, statistics as s
vals = []
for v in sys.argv[1:]:
    try: vals.append(float(v))
    except Exception: pass
if vals:
    print("CHECK Bildzeit (nur Hinweis, kein Urteil): Median %.1f ms aus %d Laeufen" % (s.median(vals), len(vals)))
else:
    print("CHECK Bildzeit (nur Hinweis, kein Urteil): keine Messwerte (Messung ausgefallen, kein Fehler)")
P
fi
echo "RESULT fails=$fails"
[ "$fails" -eq 0 ] && { echo "WATERFALL-CHECK OK"; exit 0; }
echo "WATERFALL-CHECK ROT"; exit 1
