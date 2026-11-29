#!/usr/bin/env bash
# T199: zwei Pruefungen gleichzeitig starten und beide Exit-Codes sammeln. Aufruf: tools/check_par.sh <a> <b>  (Namen ohne tools/ und .sh).
# Jede bekommt eine eigene Render-Sperre (PW_RENDER_LOCK, sonst teilen sich alle Pruefskripte procworld-render.lock und flock macht die zwei
# wieder hintereinander) und ein eigenes Protokoll. Ausgabe: je Pruefung rc und Dauer, danach ihre CHECK-Zeilen. Exit 0 nur, wenn beide 0 sind.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ $# -eq 2 ] || { echo "Aufruf: tools/check_par.sh <pruefung_a> <pruefung_b>"; exit 2; }
D=$(mktemp -d)
run() {  # $1 Name
  local t0=$(date +%s)
  PW_RENDER_LOCK="${TMPDIR:-/tmp}/procworld-render-$1.lock" "tools/$1.sh" > "$D/$1.out" 2>&1
  local rc=$?
  echo "$rc $(( $(date +%s) - t0 ))" > "$D/$1.rc"
}
t0=$(date +%s)
run "$1" & PA=$!
run "$2" & PB=$!
wait $PA; wait $PB
RC=0
for n in "$1" "$2"; do
  read -r rc dur < "$D/$n.rc"
  echo "== $n rc=$rc (${dur} s)"
  grep -E "^CHECK|ROT|OK$" "$D/$n.out"
  [ "$rc" -eq 0 ] || RC=1
done
echo "GESAMT $(( $(date +%s) - t0 )) s (beide parallel), Protokolle in $D"
exit $RC
