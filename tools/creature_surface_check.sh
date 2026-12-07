#!/usr/bin/env bash
# T342: Oberflaeche der Kreaturen. Teile (Exit 1 bei FAIL):
#   geometry  Raster, Dreiecke, Grenzfaelle, Stufen 0/2 unveraendert (kopflos)
#   consts    Hash aller Kampf-/Treffer-Konstanten (Kreaturen, Ponys, Wildtiere) gleich dem Stand 2924 (bitgleich)
#   images    8 m und 40 m, Wolf/Riese/Pony/Spielerfigur: Streuung, Grenzen, Randabfall; GEGENPROBE: dieselbe Pruefung auf den Bildern des Stands 2924 muss ROT sein
#   time      Bildzeit mit 160 Kreaturen + 20 Figuren, abwechselnd Stand 2924 und neu (je CS_RUNS Laeufe), Median-Verhaeltnis <= 1,05
# Aufruf: tools/creature_surface_check.sh [geometry|consts|images|time]   (Vorgabe: alles). Referenzstand CS_REF_COMMIT (Vorgabe c74f419 = Build 2924).
# Bilder: CS_OUT (Vorgabe Temp-Ordner, wird ausgegeben); mit CS_LIT=1 zusaetzlich beleuchtete Bilder (kl_*) fuer die Sichtpruefung.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
here=$(pwd)
export GODOT_SILENCE_ROOT_WARNING=1 VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
part=${1:-all}
godot --headless --path . --import >/dev/null 2>&1 || true
T=$(mktemp -d); REF=""
cleanup() { [ -n "$REF" ] && git worktree remove --force "$REF" >/dev/null 2>&1; rm -rf "$T"; }
trap cleanup EXIT
fails=0
ref_commit=${CS_REF_COMMIT:-c74f419}
mkref() {
  [ -n "$REF" ] && return 0
  REF="$T/ref"
  git worktree add --detach "$REF" "$ref_commit" >/dev/null 2>&1 || { echo "CHECK Referenzstand $ref_commit FAIL nicht auschecken"; exit 1; }
  cp scripts/render_round.gd "$REF/scripts/render_round.gd"
  sed -i '0,/\t\t"licht":/s//\t\t"kreaturen":\n\t\t\tawait RenderRound.creature_shots(self, out_dir, "kr")\n\t\t"kreaturzeit":\n\t\t\tawait RenderRound.creature_time(self, out_dir)\n\t\t"licht":/' "$REF/scripts/world.gd"
  ( cd "$REF" && godot --headless --path . --import >/dev/null 2>&1 || true )
}
shoot() {   # Ordner, Arbeitsbaum, RENDER_ARGS
  local dir=$1 tree=$2 rargs=$3
  mkdir -p "$dir"
  RENDER_ARGS="$rargs" "$tree/tools/render.sh" "$dir" > "$dir.log" 2>&1
  [ -f "$dir/kr_player_40m.png" ] || [ -f "$dir/zeit.txt" ] || { echo "CHECK Render $dir FAIL ($(grep -E 'ERROR|SCRIPT' "$dir.log" | head -2 | tr '\n' ' '))"; fails=$((fails+1)); }
}
report() {   # Name, Ausgabe, erwartet (OK|ROT)
  local name=$1 out=$2 want=$3
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|CREATURE-SURFACE|SCRIPT ERROR|Parse Error" | cut -c1-240
  if printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; then echo "SCRIPT-FEHLER in $name"; fails=$((fails+1)); return; fi
  if [ "$want" = OK ]; then printf '%s\n' "$out" | grep -q "CREATURE-SURFACE [a-z]* OK" || { echo "CREATURE-SURFACE $name ROT"; fails=$((fails+1)); }
  else printf '%s\n' "$out" | grep -q "CREATURE-SURFACE [a-z]* ROT" && echo "GEGENPROBE $name: ROT wie verlangt" || { echo "GEGENPROBE $name: NICHT rot - die Pruefung kann den Fehlerfall nicht fassen"; fails=$((fails+1)); }; fi
}
if [ "$part" = all ] || [ "$part" = geometry ]; then
  report geometry "$(timeout 200 godot --headless --path . --script res://tools/creature_surface_check.gd -- mode=geometry 2>&1)" OK
fi
if [ "$part" = all ] || [ "$part" = consts ]; then
  mkref
  new=$(timeout 100 godot --headless --path . --script res://tools/creature_consts.gd 2>&1 | grep CONSTS)
  cp tools/creature_consts.gd "$REF/tools/creature_consts.gd"
  old=$(cd "$REF" && timeout 100 godot --headless --path . --script res://tools/creature_consts.gd 2>&1 | grep CONSTS)
  echo "INFO Konstanten neu: $new | Stand 2924: $old"
  if [ -n "$new" ] && [ "$new" = "$old" ]; then echo "CHECK Kampfkonstanten bitgleich zu 2924 OK $new"; else echo "CHECK Kampfkonstanten bitgleich zu 2924 FAIL"; fails=$((fails+1)); fi
fi
if [ "$part" = all ] || [ "$part" = images ]; then
  mkref
  out=${CS_OUT:-$T/img}; mkdir -p "$out"
  shoot "$out/neu_a" "$here" "--only kreaturen"
  shoot "$out/neu_f" "$here" "--only kreaturen --flach"
  shoot "$out/neu_n" "$here" "--only kreaturen --norand"
  shoot "$out/alt_a" "$REF" "--only kreaturen"
  shoot "$out/alt_f" "$REF" "--only kreaturen --flach"
  [ -n "${CS_LIT:-}" ] && { shoot "$out/neu_l" "$here" "--only kreaturen --lit"; shoot "$out/alt_l" "$REF" "--only kreaturen --lit"; }
  echo "INFO Bilder in $out (neu_* = neuer Stand: a voll, f ohne Streuung/Oberflaeche/Rand, n ohne Rand; alt_* = Stand $ref_commit; *_l beleuchtet)"
  report images "$(timeout 300 godot --headless --path . --script res://tools/creature_surface_check.gd -- mode=images a="$out/neu_a" f="$out/neu_f" n="$out/neu_n" 2>&1)" OK
  echo "--- Gegenprobe: Stand $ref_commit ---"
  report images-alt "$(timeout 300 godot --headless --path . --script res://tools/creature_surface_check.gd -- mode=images a="$out/alt_a" f="$out/alt_f" n="$out/alt_a" 2>&1)" ROT
fi
if [ "$part" = all ] || [ "$part" = time ]; then
  mkref
  runs=${CS_RUNS:-3}; ro=(); rn=()
  for i in $(seq 1 "$runs"); do
    shoot "$T/zalt$i" "$REF" "--only kreaturzeit"; shoot "$T/zneu$i" "$here" "--only kreaturzeit"
    ro+=("$(sed -n 's/median_ms=\([0-9.]*\).*/\1/p' "$T/zalt$i/zeit.txt")"); rn+=("$(sed -n 's/median_ms=\([0-9.]*\).*/\1/p' "$T/zneu$i/zeit.txt")")
  done
  echo "INFO Median je Lauf (ms): alt ${ro[*]} | neu ${rn[*]}"
  python3 - "${ro[*]}" "${rn[*]}" <<'PY' || fails=$((fails+1))
import sys, statistics
o=[float(x) for x in sys.argv[1].split()]; n=[float(x) for x in sys.argv[2].split()]
r=statistics.median(n)/statistics.median(o)
print("CHECK Bildzeit neu/alt <= 1,05", "OK" if r<=1.05 else "FAIL", "%.3f (alt %.0f ms, neu %.0f ms)"%(r,statistics.median(o),statistics.median(n)))
sys.exit(0 if r<=1.05 else 1)
PY
fi
[ "$fails" -eq 0 ] && echo "CREATURE-SURFACE-CHECK OK" || { echo "CREATURE-SURFACE-CHECK ROT ($fails)"; exit 1; }
