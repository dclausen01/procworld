#!/usr/bin/env bash
# Rendert die Welt headless (Xvfb + Vulkan/llvmpipe) und legt PNGs ab.
# Aufruf: tools/render.sh [ausgabeordner]   (Default: ./renders)
#
# Zwei Schutzgeländer, weil ein Render sonst beliebig lange hängt (beobachtet:
# 6+ Minuten bei 140 % CPU ohne PNG, als zwei Läufe gleichzeitig starteten):
#   - flock: nur ein Render gleichzeitig, weitere warten
#   - timeout: harter Abbruch nach RENDER_TIMEOUT Sekunden
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="${1:-$here/renders}"
mkdir -p "$out"

export GODOT_SILENCE_ROOT_WARNING=1
export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"

cd "$here"

# Global class_names (HeightField, WorldConfig) landen erst im Script-Cache,
# wenn einmal importiert wurde. Ohne das schlägt der Lauf mit
# "Could not find type" fehl.
GODOT_SILENCE_ROOT_WARNING=1 timeout 120 godot --headless --path . --import >/dev/null 2>&1 || true

exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"
flock 9

set +e
timeout "${RENDER_TIMEOUT:-480}" xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy \
        --resolution 1280x720 -- --render "$out" ${RENDER_ARGS:-}
rc=$?
set -e

if [ "$rc" -eq 124 ]; then
  echo "RENDER ZEITUEBERSCHREITUNG nach ${RENDER_TIMEOUT:-480}s — kein vollständiges Bild." >&2
fi
exit "$rc"
