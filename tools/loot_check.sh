#!/usr/bin/env bash
# T166: Beute, Trophaeen, Raeucherwerk. Rezeptliste vorher (Stand vor T166, eigene Arbeitskopie) / nachher, lokale Pruefung mit Render 117,
# Hub-Test (procworld-server/tools/t166_test.py) und Koop (tools/loot_hub_check.sh). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
BEFORE_REV=${BEFORE_REV:-c55741e}
T=$(mktemp -d)
cleanup() { git worktree remove --force "$T/old" >/dev/null 2>&1; rm -rf "$T"; }
trap cleanup EXIT
git worktree add -q "$T/old" "$BEFORE_REV" || exit 1
cp tools/recipe_dump.gd "$T/old/tools/recipe_dump.gd"
(cd "$T/old" && godot --headless --path . --import >/dev/null 2>&1; godot --headless --path . --script res://tools/recipe_dump.gd -- "$T/before.txt" 2>&1 | grep DUMP | sed 's/^/[vorher] /')
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . --script res://tools/recipe_dump.gd -- "$T/now.txt" 2>&1 | grep DUMP
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(RECIPES_BEFORE="$T/before.txt" RECIPES_NOW="$T/now.txt" timeout "${RENDER_TIMEOUT:-600}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/loot_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
N1=$(printf '%s\n' "$out" | grep -c "^CHECK")
RC=0
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || RC=1
HUBT="$(cd .. && pwd)/procworld-server/tools/t166_test.py"
hout=$(timeout 300 python3 "$HUBT" 2>&1); hrc=$?
printf '%s\n' "$hout" | grep -E "^CHECK|^METRIC"
N2=$(printf '%s\n' "$hout" | grep -c "^CHECK")
{ [ "$hrc" -eq 0 ] && ! printf '%s\n' "$hout" | grep -q "FAIL"; } || RC=1
exec 9>&-
N3=0
if [ -f tools/loot_hub_check.sh ]; then
  kout=$(bash tools/loot_hub_check.sh 2>&1); krc=$?
  printf '%s\n' "$kout" | grep -E "^CHECK|^METRIC|ROT"
  N3=$(printf '%s\n' "$kout" | grep -c "^CHECK")
  [ "$krc" -eq 0 ] || RC=1
fi
echo "BEUTE-PRUEFUNGEN: Godot $N1 + Hub $N2 + Koop $N3 = $((N1 + N2 + N3))"
[ "$RC" -eq 0 ] || { echo "LOOT-CHECK ROT"; exit 1; }
echo "LOOT-CHECK OK"
