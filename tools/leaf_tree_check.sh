#!/usr/bin/env bash
# T354: Laubbaum-Kronen am gebauten Netz (netz) und im Bild (bild) messen. Aufruf: tools/leaf_tree_check.sh [netz|bild|fest|zeit]
# fest = uebrige Arten bitgleich zum Stand LEAF_REF (Standard f7c96ad = Build 2926); zeit = Bildzeit Laubwald Stand LEAF_REF gegen jetzt (<= +5 %).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mode=${1:-netz}
OUT=${LEAF_OUT:-}
[ -n "$OUT" ] && mkdir -p "$OUT"
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"; [ -d "$D.ref" ] && git worktree remove --force "$D.ref" >/dev/null 2>&1' EXIT
LEAF_REF=${LEAF_REF:-f7c96ad}
ref_tree() {
  git worktree add --detach "$D.ref" "$LEAF_REF" >/dev/null 2>&1 || { echo "Referenzstand $LEAF_REF fehlt"; exit 1; }
  cp tools/leaf_tree_check.gd "$D.ref/tools/"
  godot --headless --path "$D.ref" --import >/dev/null 2>&1 || true
}
run() {  # $1 Projektordner, $2 Modus
  XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-900}" xvfb-run -a -s "-screen 0 800x720x24" \
    godot --path "$1" --rendering-driver vulkan --audio-driver Dummy --resolution 800x720 --script res://tools/leaf_tree_check.gd -- "$2" "$OUT" 2>&1
}
if [ "$mode" = fest ]; then
  ref_tree
  a=$(XDG_DATA_HOME=$D timeout 600 godot --headless --path "$D.ref" --script res://tools/leaf_tree_check.gd -- netz 2>&1 | grep "METRIC fest")
  b=$(XDG_DATA_HOME=$D timeout 600 godot --headless --path . --script res://tools/leaf_tree_check.gd -- netz 2>&1 | grep "METRIC fest")
  n=$(printf '%s\n' "$b" | grep -c "METRIC fest")
  if [ "$n" -eq 24 ] && [ "$a" = "$b" ]; then echo "UEBRIGE ARTEN BITGLEICH ($n Netze: 8 Arten x 3 Formstufen) OK"; exit 0; fi
  diff <(printf '%s\n' "$a") <(printf '%s\n' "$b"); echo "UEBRIGE ARTEN ROT ($n Netze)"; exit 1
fi
if [ "$mode" = zeit ]; then
  exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
  ref_tree
  alt=(); neu=()
  for i in 1 2 3 4; do
    alt+=("$(run "$D.ref" zeit | awk '/METRIC zeit/{print $(NF-1)}')")
    neu+=("$(run . zeit | awk '/METRIC zeit/{print $(NF-1)}')")
  done
  echo "METRIC zeit alt ${alt[*]} | neu ${neu[*]}"
  python3 - "${alt[@]}" -- "${neu[@]}" <<'P'
import sys, statistics as s
i = sys.argv.index('--')
a = s.median(map(float, sys.argv[1:i])); b = s.median(map(float, sys.argv[i+1:]))
ok = b / a <= 1.05
print("CHECK Bildzeit Laubwald <= +5 %%: %.1f -> %.1f ms, Verhaeltnis %.3f %s" % (a, b, b / a, "OK" if ok else "FAIL"))
sys.exit(0 if ok else 1)
P
  exit $?
fi
if [ "$mode" = netz ]; then
  out=$(XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-600}" godot --headless --path . --script res://tools/leaf_tree_check.gd -- netz 2>&1); rc=$?
else
  exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
  out=$(XDG_DATA_HOME=$D timeout "${RENDER_TIMEOUT:-900}" xvfb-run -a -s "-screen 0 800x720x24" \
    godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 800x720 --script res://tools/leaf_tree_check.gd -- bild "$OUT" 2>&1); rc=$?
fi
printf '%s\n' "$out" | grep -E "CHECK|METRIC|RESULT|SCRIPT ERROR|Parse Error|at: "
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
if [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q "RESULT fails=0"; then echo "LAUBBAUM $mode OK"; else echo "LAUBBAUM $mode ROT (Exit $rc)"; exit 1; fi
