#!/usr/bin/env bash
# T352/T353: Bildzeit-Median am Kochplatz (Lagerfeuer + Kamin + Topf + laufendes Kochen) gegen den Referenzstand COOK_REF (Vorgabe 7fdc192 =
# master vor T352, dort nur der Kamin), je dreimal abwechselnd unter xvfb, Median der Mediane, <= +5 %. Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1 VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
godot --headless --path . --import >/dev/null 2>&1 || true
D=$(mktemp -d); trap 'rm -rf "$D"; [ -d "$D.ref" ] && git worktree remove --force "$D.ref" >/dev/null 2>&1' EXIT
run() {
  XDG_DATA_HOME=$D timeout 600 xvfb-run -a -s "-screen 0 800x600x24" \
    godot --path "$1" --rendering-driver vulkan --audio-driver Dummy --resolution 800x600 --script res://tools/cooking_time_check.gd 2>&1
}
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
REF=${COOK_REF:-7fdc192}
git worktree add --detach "$D.ref" "$REF" >/dev/null 2>&1 || { echo "CHECK Referenzstand $REF auschecken FAIL"; echo "COOKING-TIME-CHECK ROT"; exit 1; }
cp tools/cooking_time_check.gd "$D.ref/tools/"
godot --headless --path "$D.ref" --import >/dev/null 2>&1 || true
alt=(); neu=()
for i in 1 2 3; do
  a=$(run "$D.ref"); n=$(run .)
  printf '%s\n' "$n" | grep -E "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER"; exit 1; }
  [ "$i" = 1 ] && printf '%s\n' "$n" | grep "^INFO"
  alt+=("$(printf '%s\n' "$a" | awk '/METRIC zeit/{print $(NF-1)}')")
  neu+=("$(printf '%s\n' "$n" | awk '/METRIC zeit/{print $(NF-1)}')")
done
echo "METRIC zeit Referenz $REF: ${alt[*]} | jetzt: ${neu[*]}"
python3 - "${alt[@]}" -- "${neu[@]}" <<'P' && { echo "COOKING-TIME-CHECK OK"; exit 0; }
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
echo "COOKING-TIME-CHECK ROT"; exit 1
