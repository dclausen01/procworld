#!/usr/bin/env bash
# Rendert die Welt headless (Xvfb + Vulkan/llvmpipe) und legt PNGs ab.
# Aufruf: tools/render.sh [ausgabeordner]   (Default: ./renders)
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out="${1:-$here/renders}"
mkdir -p "$out"

export GODOT_SILENCE_ROOT_WARNING=1
export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"

cd "$here"
# Global class_names (HeightField, WorldConfig) landen erst im Script-Cache,
# wenn einmal importiert wurde. Ohne das schlaegt der Lauf mit "Could not find type" fehl.
GODOT_SILENCE_ROOT_WARNING=1 godot --headless --path . --import >/dev/null 2>&1 || true

xvfb-run -a -s "-screen 0 1280x720x24" \
  godot --path . --rendering-driver vulkan --audio-driver Dummy \
        --resolution 1280x720 -- --render "$out"
