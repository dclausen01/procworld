#!/usr/bin/env bash
# T235: schwache GPU (Intel UHD, Treiberausfall). xvfb + llvmpipe. Exit 1 bei FAIL.
#  1 OpenGL-Start (gl_compatibility/opengl3): 0 Script-Fehler, 300 Bilder ohne Geraeteverlust, Bildzeit nicht schlechter als Vulkan "Hoch"
#    (die Ticket-Grenze 33 ms ist unter llvmpipe nicht erreichbar: ein Bild kostet dort ~600 ms, siehe docs/TICKETS.md T235)
#  2 Vulkan "Hoch" laeuft wie bisher; Preset "Sparsam": Bildzeit >= 25 % besser, Himmelanteil +10 % (relativ), Schatten weg (<= 20 Pixel Rauschgrenze, bei Hoch > 500)
#  3 erzwungener Geraeteverlust: Meldung im Fenster, Spielstand vorher geschrieben, Rueckgabewert 3 (nicht 139)
# Aufruf: tools/lowgpu_check.sh [teil]   teil = gl | preset | force (Vorgabe: alles). Mutanten: LOWGPU_N=<Bilder> nur fuer Entwicklung.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1 VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
which_=${1:-all}
godot --headless --path . --import >/dev/null 2>&1 || true
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
echo '{}' > "$T/hoch.json"; echo '{"gfx_low": true}' > "$T/sparsam.json"
fails=0
check() { printf 'CHECK %s %s %s\n' "$1" "$([ "$2" = 1 ] && echo 'OK ' || echo FAIL)" "$3"; [ "$2" = 1 ] || fails=$((fails+1)); }
# run NAME PRESET DRIVER [METHOD] -- gd-args   -> $T/NAME.out, $T/NAME.rc
run() {
  local name=$1 preset=$2 drv=$3 meth=$4; shift 4
  local ua="$T/ua_$name"; mkdir -p "$ua"
  local extra=(); [ -n "$meth" ] && extra=(--rendering-method "$meth")
  PW_CFG_PATH="$T/$preset.json" XDG_DATA_HOME="$ua" timeout "${RENDER_TIMEOUT:-560}" xvfb-run -a -s "-screen 0 1280x720x24" \
    godot --path . --rendering-driver "$drv" "${extra[@]}" --audio-driver Dummy --resolution 1280x720 --script res://tools/lowgpu_check.gd -- "$@" > "$T/$name.out" 2>&1
  echo $? > "$T/$name.rc"
  grep -E "INFO Renderer|METRIC|CHECK|GERAETEVERLUST" "$T/$name.out" | cut -c1-220
  if grep -qE "SCRIPT ERROR|Parse Error" "$T/$name.out"; then echo "SCRIPT-FEHLER in $name:"; grep -E "SCRIPT ERROR|Parse Error" "$T/$name.out" | head -3; fails=$((fails+1)); fi
}
val() { grep -E "^$2 " "$T/$1.out" | tail -1 | cut -d' ' -f2; }
N=${LOWGPU_N:-30}

if [ "$which_" = all ] || [ "$which_" = preset ] || [ "$which_" = gl ]; then
  run vk_hoch hoch vulkan "" mode=measure n=$N
  [ "$which_" != gl ] && run vk_spar sparsam vulkan "" mode=measure n=$N
fi
if [ "$which_" = all ] || [ "$which_" = gl ]; then
  run gl_hoch hoch opengl3 gl_compatibility mode=measure n=${LOWGPU_GL_N:-300} nosky=1
  glf=$(val gl_hoch FRAMES); glm=$(val gl_hoch MEDIAN); vkm=$(val vk_hoch MEDIAN)
  lost=$(grep -ciE "device was lost|DEVICE_LOST" "$T/gl_hoch.out")
  check "OpenGL-Start: renderer gl_compatibility/opengl3 aktiv" "$(grep -q 'INFO Renderer: opengl3 / gl_compatibility' "$T/gl_hoch.out" && echo 1 || echo 0)" "$(grep 'INFO Renderer' "$T/gl_hoch.out" | head -1 | cut -c1-90)"
  check "OpenGL-Start: ${glf:-0} Bilder (>= 300) ohne Geraeteverlust, Rueckgabewert 0" "$([ "${glf:-0}" -ge "${LOWGPU_GL_N:-300}" ] && [ "$lost" = 0 ] && [ "$(cat $T/gl_hoch.rc)" = 0 ] && echo 1 || echo 0)" "Bilder ${glf:-0}, Verlustmeldungen $lost, rc $(cat $T/gl_hoch.rc)"
  check "OpenGL-Bildzeit Median ${glm:-?} ms nicht schlechter als Vulkan Hoch ${vkm:-?} ms" "$(python3 -c "print(1 if float('${glm:-1e9}') <= float('${vkm:-0}') else 0)")" "Verhaeltnis $(python3 -c "print('%.2f' % (float('${glm:-1}')/float('${vkm:-1}')))" 2>/dev/null)"
  echo "INFO Ticket-Grenze 33 ms: unter llvmpipe nicht erreichbar (OpenGL ${glm:-?} ms je Bild 1280x720); gilt fuer echte Intel-UHD-Messung durch Dennis"
fi
if [ "$which_" = all ] || [ "$which_" = preset ]; then
  hm=$(val vk_hoch MEDIAN); sm=$(val vk_spar MEDIAN); hs=$(val vk_hoch SKY); ss=$(val vk_spar SKY); hh=$(val vk_hoch SHADOW); sh=$(val vk_spar SHADOW)
  check "Vulkan Hoch laeuft wie bisher: MSAA 4x (2), Fernebene 8000, keine Bildratengrenze" "$(grep -q 'INFO Renderer: vulkan / forward_plus, Preset gfx_low=false, MSAA 2, max_fps 0, Fernebene 8000' "$T/vk_hoch.out" && echo 1 || echo 0)" "$(grep 'INFO Renderer' "$T/vk_hoch.out" | cut -c20-140)"
  check "Preset Sparsam gesetzt: MSAA aus (0), Bildrate 60, Schatten aus, Fernebene 4800, Nebelanfang 132 (60 %)" "$(grep -q 'Preset gfx_low=true, MSAA 0, max_fps 60, Fernebene 4800, Nebelanfang 132' "$T/vk_spar.out" && grep -q 'Sonne an: false' "$T/vk_spar.out" && echo 1 || echo 0)" "$(grep 'INFO Renderer' "$T/vk_spar.out" | cut -c50-150)"
  check "Preset Sparsam: Bildzeit sinkt gegen Hoch um >= 25 % ($hm -> $sm ms)" "$(python3 -c "print(1 if float('$sm') <= 0.75*float('$hm') else 0)")" "$(python3 -c "print('%.1f %%' % (100*(1-float('$sm')/float('$hm'))))")"
  check "Preset Sparsam: Himmelanteil +10 % (relativ) gegen Hoch ($hs -> $ss %)" "$(python3 -c "print(1 if float('$ss') >= 1.10*float('$hs') else 0)")" "$(python3 -c "print('%+.1f %% (%+.2f Punkte)' % (100*(float('$ss')/float('$hs')-1), float('$ss')-float('$hs')))")"
  check "Schatten: Pruefstelle (Block auf Land, Sonne 70 Grad) wirft bei Hoch $hh Pixel (> 500), bei Sparsam $sh (<= 20 = Rauschgrenze der Probe)" "$([ "${hh:-0}" -gt 500 ] && [ "${sh:-99}" -le 20 ] && echo 1 || echo 0)" "Hoch $hh, Sparsam $sh"
fi
if [ "$which_" = all ] || [ "$which_" = force ]; then
  run force hoch vulkan "" mode=force --force-device-lost
  rc=$(cat "$T/force.rc")
  check "Geraeteverlust erzwungen: Rueckgabewert 3 (nicht 139, nicht 0)" "$([ "$rc" = 3 ] && echo 1 || echo 0)" "rc $rc"
  check "Geraeteverlust: Meldung 'GERAETEVERLUST' im Protokoll, Spielstand gesichert" "$(grep -q 'GERAETEVERLUST.*Spielstand gesichert' "$T/force.out" && echo 1 || echo 0)" "$(grep GERAETEVERLUST "$T/force.out" | head -1 | cut -c1-120)"
fi
[ "$fails" -eq 0 ] && ! grep -q " FAIL " <(cat "$T"/*.out 2>/dev/null) || { echo "LOWGPU ROT ($fails)"; exit 1; }
echo "LOWGPU OK"
