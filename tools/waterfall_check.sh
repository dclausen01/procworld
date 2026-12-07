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
  REF=${WATERFALL_REF:-56d8502}
  if git worktree add --detach "$D.ref" "$REF" >/dev/null 2>&1; then
    cp tools/waterfall_check.gd "$D.ref/tools/"
    godot --headless --path "$D.ref" --import >/dev/null 2>&1 || true
    alt=(); neu=()
    for i in 1 2 3; do
      alt+=("$(run "$D.ref" zeit | awk '/METRIC zeit/{print $(NF-1)}')")
      neu+=("$(run . zeit | awk '/METRIC zeit/{print $(NF-1)}')")
    done
    echo "METRIC zeit Referenz $REF: ${alt[*]} | jetzt: ${neu[*]}"
    python3 - "${alt[@]}" -- "${neu[@]}" <<'P' || fails=$((fails+1))
import sys, statistics as s
i = sys.argv.index('--')
try:
    a = s.median(map(float, sys.argv[1:i])); b = s.median(map(float, sys.argv[i+1:]))
except Exception:
    print("CHECK Bildzeit-Median <= +5 % FAIL keine Messwerte"); sys.exit(1)
ok = b / a <= 1.05
print("CHECK Bildzeit-Median <= +5 %%: %.1f -> %.1f ms, Verhaeltnis %.3f %s" % (a, b, b / a, "OK" if ok else "FAIL"))
sys.exit(0 if ok else 1)
P
  else
    echo "CHECK Bildzeit: Referenzstand $REF auschecken FAIL"; fails=$((fails+1))
  fi
fi
echo "RESULT fails=$fails"
[ "$fails" -eq 0 ] && { echo "WATERFALL-CHECK OK"; exit 0; }
echo "WATERFALL-CHECK ROT"; exit 1
