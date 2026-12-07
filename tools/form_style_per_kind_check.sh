#!/usr/bin/env bash
# T346: Formstufe je Objektart (Baeume / Tiere / Steine / Buesche). Teile, Exit 1 bei FAIL:
#   geometry : jede Art folgt nur ihrer Stufe, Kombinationen, Spieler-Datei (alt/fehlend/kaputt), Sichern (kopflos)
#   world    : echte Welt, vier F1-Zeilen + "Alle auf ...", sofort wirksam, Nachbarn unberuehrt, alte und kaputte Datei beim Start (kopflos)
#   probe    : Gegenprobe: dieselbe Datei im Stand 2924 (FORM_REF_COMMIT, Vorgabe 9c19de1) muss ROT sein, im neuen Stand gruen
#   images   : Reihenbild je Art gegen das Bild mit gemeinsamer Stufe (<= 2 %), Stand 2924 als Gegenprobe (Xvfb, 7 Renderlaeufe; Ordner $FORM_KIND_OUT wiederverwendbar)
#   time     : Bildzeit im Waldblick, abwechselnd Stand 2924 / neu (Median ueber 60 Bilder, KIND_RUNS Durchgaenge), Grenze +3 %
# Aufruf: tools/form_style_per_kind_check.sh [geometry|world|probe|images|time|all]   (Vorgabe: ohne time)
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
here=$(pwd)
export GODOT_SILENCE_ROOT_WARNING=1 VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
part=${1:-default}
ref_commit=${FORM_REF_COMMIT:-9c19de1}
godot --headless --path . --import >/dev/null 2>&1 || true
T=$(mktemp -d); REF=""
cleanup() { [ -n "$REF" ] && git worktree remove --force "$REF" >/dev/null 2>&1; rm -rf "$T"; }
trap cleanup EXIT
fails=0
want() { [ "$part" = all ] || [ "$part" = "$1" ] || { [ "$part" = default ] && [ "$1" != time ]; }; }
run_part() {   # name, kommando...
  local name=$1; shift
  local out; out=$("$@" 2>&1); local rc=$?
  printf '%s\n' "$out" | grep -E "CHECK|METRIC|INFO|FORM-KIND|SCRIPT ERROR|Parse Error" | cut -c1-280
  if printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error"; then echo "SCRIPT-FEHLER in $name"; fails=$((fails+1)); return; fi
  { [ "$rc" -eq 0 ] && printf '%s\n' "$out" | grep -q "FORM-KIND ${name%%:*} OK"; } || { echo "FORM-KIND $name ROT (Exit $rc)"; fails=$((fails+1)); }
}
make_ref() {
  [ -n "$REF" ] && return 0
  REF="$T/ref"
  git worktree add --detach "$REF" "$ref_commit" >/dev/null 2>&1 || { echo "CHECK Referenzstand $ref_commit FAIL nicht auschecken"; exit 1; }
  cp scripts/render_round.gd "$REF/scripts/render_round.gd"
  cp tools/form_style_per_kind_probe.gd "$REF/tools/"
  if ! grep -q '"formzeit"' "$REF/scripts/world.gd"; then
    sed -i '0,/\t\t"licht":/s//\t\t"formzeit":\n\t\t\tawait RenderRound.form_time(self, out_dir)\n\t\t"licht":/' "$REF/scripts/world.gd"
  fi
  ( cd "$REF" && godot --headless --path . --import >/dev/null 2>&1 || true )
}
if want geometry; then
  rm -f "$T/g.json"
  run_part geometry env PW_CFG_PATH="$T/g.json" timeout 400 godot --headless --path . --script res://tools/form_style_per_kind_check.gd -- mode=geometry
fi
if want world; then
  echo '{"form_style": 2}' > "$T/old.json"
  echo '{"form_trees": "x", "form_creatures": 1.5, "form_rocks": 9, "form_bushes": null}' > "$T/bad.json"
  rm -f "$T/w.json"
  run_part world env PW_CFG_PATH="$T/w.json" XDG_DATA_HOME="$T/xdg" timeout 500 godot --headless --path . --audio-driver Dummy --script res://tools/form_style_per_kind_check.gd -- mode=world expect=default
  run_part world:alt env PW_CFG_PATH="$T/old.json" XDG_DATA_HOME="$T/xdg" timeout 500 godot --headless --path . --audio-driver Dummy --script res://tools/form_style_per_kind_check.gd -- mode=world expect=alt2
  run_part world:kaputt env PW_CFG_PATH="$T/bad.json" XDG_DATA_HOME="$T/xdg" timeout 500 godot --headless --path . --audio-driver Dummy --script res://tools/form_style_per_kind_check.gd -- mode=world expect=kaputt
fi
if want probe; then
  echo "== Gegenprobe: Stand $ref_commit muss ROT sein =="
  make_ref
  out=$( cd "$REF" && env PW_CFG_PATH="$T/p_ref.json" timeout 300 godot --headless --path . --script res://tools/form_style_per_kind_probe.gd 2>&1 )
  printf '%s\n' "$out" | grep -E "CHECK" | cut -c1-200
  nfail=$(printf '%s\n' "$out" | grep -c "CHECK .* FAIL")
  if [ "$nfail" -ge 3 ]; then echo "CHECK Gegenprobe Stand $ref_commit ist rot ($nfail FAIL) OK"; else echo "CHECK Gegenprobe Stand $ref_commit ist rot FAIL (nur $nfail FAIL)"; fails=$((fails+1)); fi
  run_part probe env PW_CFG_PATH="$T/p_new.json" timeout 300 godot --headless --path . --script res://tools/form_style_per_kind_probe.gd
fi
if want images; then
  out_dir=${FORM_KIND_OUT:-$T/img}; mkdir -p "$out_dir"
  make_ref
  echo '{"form_style": 1}' > "$T/c1.json"
  echo '{"form_style": 0}' > "$T/c0.json"
  echo '{"form_style": 2}' > "$T/c2.json"
  echo '{"form_trees": 0, "form_creatures": 2, "form_rocks": 1, "form_bushes": 2}' > "$T/cx.json"
  echo '{"form_style": 1, "form_trees": 2, "form_creatures": 1, "form_rocks": 2, "form_bushes": 0}' > "$T/crc.json"
  rm -f "$T/none.json"
  shoot() {   # Name, Arbeitsbaum, Argumente, Umgebung...
    local name=$1 tree=$2 args=$3; shift 3
    [ -f "$out_dir/$name/formen_reihe.slots" ] && { echo "INFO Bild $name schon vorhanden"; return; }
    mkdir -p "$out_dir/$name"
    env "$@" RENDER_ARGS="$args" "$tree/tools/render.sh" "$out_dir/$name" > "$T/$name.log" 2>&1
    [ -f "$out_dir/$name/formen_reihe.slots" ] || { echo "CHECK Bild $name FAIL kein Render ($(tail -2 "$T/$name.log" | tr '\n' ' '))"; fails=$((fails+1)); }
  }
  shoot n0 "$here" "--only formen --nur-reihe --breit" PW_CFG_PATH="$T/c0.json"
  shoot n1 "$here" "--only formen --nur-reihe --breit" PW_CFG_PATH="$T/c1.json"
  shoot n2 "$here" "--only formen --nur-reihe --breit" PW_CFG_PATH="$T/c2.json"
  shoot cd "$here" "--only formen --nur-reihe --breit" PW_CFG_PATH="$T/none.json"
  shoot cx "$here" "--only formen --nur-reihe --breit" PW_CFG_PATH="$T/cx.json"
  shoot live "$here" "--only formen --nur-reihe --breit --live-kind=trees:2,creatures:1,rocks:2,bushes:0" PW_CFG_PATH="$T/c1.json"
  shoot rc "$REF" "--only formen --nur-reihe --breit" PW_CFG_PATH="$T/crc.json"
  echo "INFO Bilder in $out_dir (n0/n1/n2 = gemeinsame Stufe, cd = Standard 2/1/2/0, cx = Baeume 0 Tiere 2 Steine 1 Buesche 2, live = Start 1, dann je Art umgeschaltet, rc = Stand $ref_commit mit denselben vier Werten)"
  run_part images env FORM_DIR="$out_dir" timeout 600 godot --headless --path . --script res://tools/form_style_per_kind_check.gd -- mode=images
fi
if want time; then
  make_ref
  runs=${KIND_RUNS:-3}
  echo '{"form_style": 1}' > "$T/t1.json"
  rm -f "$T/tnone.json"
  alt=(); neu=(); neu1=()
  one() {   # Arbeitsbaum, cfg -> Median ms
    local d="$T/z$RANDOM"; mkdir -p "$d"
    env PW_CFG_PATH="$2" RENDER_ARGS="--only formzeit" "$1/tools/render.sh" "$d" > "$d.log" 2>&1
    sed -n 's/.*median_ms=\([0-9.]*\).*/\1/p' "$d/zeit.txt" 2>/dev/null
  }
  for i in $(seq "$runs"); do
    a=$(one "$REF" "$T/t1.json"); n=$(one "$here" "$T/tnone.json"); n1=$(one "$here" "$T/t1.json")
    echo "INFO Durchgang $i: alt $a ms, neu (Standard 2/1/2/0) $n ms, neu (alle 1) $n1 ms"
    alt+=("$a"); neu+=("$n"); neu1+=("$n1")
  done
  med() { printf '%s\n' "$@" | sort -n | awk '{a[NR]=$1} END{print a[int((NR+1)/2)]}'; }
  ma=$(med "${alt[@]}"); mn=$(med "${neu[@]}"); m1=$(med "${neu1[@]}")
  r=$(awk -v a="$ma" -v n="$mn" 'BEGIN{printf "%.3f", n/a}'); r1=$(awk -v a="$ma" -v n="$m1" 'BEGIN{printf "%.3f", n/a}')
  echo "METRIC Bildzeit Median: alt $ma ms, neu Standard $mn ms (Verhaeltnis $r), neu alle auf 1 $m1 ms (Verhaeltnis $r1)"
  if awk -v r="$r" 'BEGIN{exit !(r<=1.03)}'; then echo "CHECK Bildzeit neu/alt <= 1,03 OK $r"; else echo "CHECK Bildzeit neu/alt <= 1,03 FAIL $r"; fails=$((fails+1)); fi
fi
[ "$fails" -eq 0 ] && echo "FORM-STYLE-PER-KIND-CHECK OK" || { echo "FORM-STYLE-PER-KIND-CHECK ROT ($fails)"; exit 1; }
