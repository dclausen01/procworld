#!/usr/bin/env bash
# T168: Tiere detaillierter. Misst erst den Stand vor T168 (Commit 5005fe5, eigene Arbeitskopie), dann den neuen und vergleicht (Pixel, Breite, Bildzeit).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p renders
BEFORE_REV=${BEFORE_REV:-5005fe5}
T=$(mktemp -d)
cleanup() { git worktree remove --force "$T/old" >/dev/null 2>&1; rm -rf "$T"; }
trap cleanup EXIT
git worktree add -q "$T/old" "$BEFORE_REV" || exit 1
cp tools/animals_check.gd "$T/old/tools/animals_check.gd"
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
run() {  # $1 = Projektordner
  (cd "$1" && godot --headless --path . --import >/dev/null 2>&1 || true)
  timeout "${RENDER_TIMEOUT:-1000}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path "$1" --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/animals_check.gd 2>&1
}
old=$(mkdir -p "$T/png"; ANIM_OUT="$T/before.json" ANIM_PNG_DIR="$T/png" run "$T/old")
printf '%s\n' "$old" | grep -E "METRIC|SCRIPT ERROR" | sed 's/^/[vorher] /'
out=$(ANIM_BEFORE="$T/before.json" ANIM_BEFORE_PNG_DIR="$T/png" run "$PWD"); rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|SCRIPT ERROR|Parse Error"
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
{ [ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL"; } || { echo "ANIMALS-CHECK ROT (Exit $rc)"; exit 1; }
echo "ANIMALS-CHECK OK"
