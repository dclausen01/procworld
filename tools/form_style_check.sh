#!/usr/bin/env bash
# T341: Formstufen 0/1/2 (Kloetzchen / Mittel / glatt). Drei Teile, Exit 1 bei FAIL:
#   geometry: Dreieckszahlen, geglaettete Normalen, Streuung, Facetten, Grenzfaelle (kopflos)
#   world:    echte Welt, F1-Auswahl, Spieler-Datei, Neustart, kaputte Datei (kopflos)
#   images:   Waldblick und Tierreihe mit gleicher Kamera je Stufe (Xvfb, 3 Bilder + Laufzeit-Umschalten); Referenz = Stand vor T341
#             (FORM_REF_COMMIT, Vorgabe b9a0973) im eigenen Arbeitsbaum, Stufe 0 dort ueber die alten Schalter.
# Aufruf: tools/form_style_check.sh [geometry|world|images]   (Vorgabe: alles). Bilder landen in $FORM_OUT (Vorgabe: ein Temp-Ordner, wird ausgegeben).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
here=$(pwd)
export GODOT_SILENCE_ROOT_WARNING=1 VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
part=${1:-all}
godot --headless --path . --import >/dev/null 2>&1 || true
T=$(mktemp -d); REF=""
cleanup() { [ -n "${KEEP_DIR:-}" ] && [ -d "$T/img" ] && { mkdir -p "$KEEP_DIR"; cp -f "$T"/img/*.png "$KEEP_DIR"/ 2>/dev/null; }; [ -n "$REF" ] && git worktree remove --force "$REF" >/dev/null 2>&1; rm -rf "$T"; }
trap cleanup EXIT
fails=0
run_part() {   # name, kommando...
  local name=$1; shift
  local out; out=$("$@" 2>&1); local rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|FORM-STYLE|SCRIPT ERROR|Parse Error" | cut -c1-260
  if printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; then echo "SCRIPT-FEHLER in $name"; fails=$((fails+1)); return; fi
  { [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q "FORM-STYLE $name OK"; } || { echo "FORM-STYLE $name ROT (Exit $rc)"; fails=$((fails+1)); }
}
if [ "$part" = all ] || [ "$part" = geometry ]; then
  run_part geometry timeout 200 godot --headless --path . --script res://tools/form_style_check.gd -- mode=geometry
fi
if [ "$part" = all ] || [ "$part" = world ]; then
  rm -f "$T/w.json"
  run_part world env PW_CFG_PATH="$T/w.json" XDG_DATA_HOME="$T/xdg" timeout 400 godot --headless --path . --audio-driver Dummy --script res://tools/form_style_check.gd -- mode=world
fi
if [ "$part" = all ] || [ "$part" = images ]; then
  out_dir=${FORM_OUT:-$T/img}; mkdir -p "$out_dir"
  ref_commit=${FORM_REF_COMMIT:-b9a0973}
  REF="$T/ref"
  git worktree add --detach "$REF" "$ref_commit" >/dev/null 2>&1 || { echo "CHECK Referenzstand $ref_commit FAIL nicht auschecken"; exit 1; }
  # Referenz: Stand vor T341 mit denselben Aufnahmefunktionen und den alten Schaltern fuer Stufe 0
  cp scripts/render_round.gd "$REF/scripts/render_round.gd"
  sed -i '0,/Modals.clear()   # T155/s//Modals.clear()   # T155\n\tif OS.get_environment("FORM_REF0") == "1":\n\t\tRuins.round_boxes = false\n\t\tVegetation.round_shapes = false/' "$REF/scripts/world.gd"
  sed -i '0,/\t\t"licht":/s//\t\t"formen":\n\t\t\tawait RenderRound.form_shots(self, out_dir, "formen")\n\t\t"licht":/' "$REF/scripts/world.gd"
  ( cd "$REF" && godot --headless --path . --import >/dev/null 2>&1 || true )
  for n in 0 1 2; do echo "{\"form_style\": $n}" > "$T/cfg$n.json"; done
  shoot() {   # Ordner, Arbeitsbaum, Umgebung..., RENDER_ARGS
    local name=$1 tree=$2 args=$3; shift 3
    mkdir -p "$out_dir/$name"
    env "$@" RENDER_ARGS="$args" "$tree/tools/render.sh" "$out_dir/$name" > "$T/$name.log" 2>&1
    [ -f "$out_dir/$name/formen_wald.png" ] || { echo "CHECK Bild $name FAIL kein Render ($(tail -2 "$T/$name.log" | tr '\n' ' '))"; fails=$((fails+1)); }
  }
  for n in 0 1 2; do shoot n$n "$here" "--only formen" PW_CFG_PATH="$T/cfg$n.json"; done
  shoot live "$here" "--only formen --live=1" PW_CFG_PATH="$T/cfg2.json"
  shoot r0 "$REF" "--only formen" FORM_REF0=1
  shoot r2 "$REF" "--only formen" FORM_REF0=0
  echo "INFO Bilder in $out_dir (n0/n1/n2 = Stufe 0/1/2, live = Start Stufe 2 und zur Laufzeit auf 1, r0/r2 = Stand $ref_commit)"
  run_part images env FORM_DIR="$out_dir" timeout 400 godot --headless --path . --script res://tools/form_style_check.gd -- mode=images
fi
[ "$fails" -eq 0 ] && echo "FORM-STYLE-CHECK OK" || { echo "FORM-STYLE-CHECK ROT ($fails)"; exit 1; }
