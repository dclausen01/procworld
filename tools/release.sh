#!/usr/bin/env bash
# T252: Release bauen. Aufruf: tools/release.sh [--dry-run] [--no-gh] [--no-export] [--notes TEXT] [--version X.Y.Z] [--build N] [--out DIR] [--base-url URL] [--repo OWNER/REPO]
#  - exportiert (ausser --no-export) Linux/Windows/macOS, erhoeht config/version (Patch) und config/build in project.godot
#  - schreibt <out>/latest.json {build, version, notes, min_protocol, files:{windows|linux|mac:{url,sha256,size}}}
#  - legt ein GitHub-Release b<build> mit Paketen und latest.json an (ausser --dry-run)
# Umgebung: PW_PROJECT (project.godot-Pfad, Pruefstand), PW_EXPORT_DIR (Standard export), PW_PROTOCOL (Standard: Updater.PROTOCOL).
# --dry-run aendert project.godot NICHT und ruft kein gh auf; --no-gh setzt Version/Build, legt aber kein Release an.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJ=${PW_PROJECT:-project.godot}; EXP=${PW_EXPORT_DIR:-export}
dry=0; nogh=0; noexp=0; notes=""; ver=""; build=""; out="release"; base=""; repo="dclausen01/procworld"
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) dry=1;; --no-export) noexp=1;; --no-gh) nogh=1;; --notes) notes=$2; shift;; --version) ver=$2; shift;;
    --build) build=$2; shift;; --out) out=$2; shift;; --base-url) base=$2; shift;; --repo) repo=$2; shift;;
    *) echo "unbekannt: $1"; exit 2;;
  esac; shift
done
cur_ver=$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$PROJ"); cur_build=$(sed -n 's/^config\/build=\([0-9]*\)/\1/p' "$PROJ")
[ -n "$cur_ver" ] && [ -n "$cur_build" ] || { echo "project.godot ohne config/version oder config/build"; exit 1; }
[ -n "$build" ] || build=$((cur_build + 1))
if [ -z "$ver" ]; then IFS=. read -r a b c <<<"$cur_ver"; ver="$a.$b.$((c + 1))"; fi
proto=${PW_PROTOCOL:-$(sed -n 's/^const PROTOCOL := \([0-9]*\).*/\1/p' scripts/updater.gd)}
[ -n "$base" ] || base="https://github.com/$repo/releases/download/b$build"
base=${base%/}
[ "$dry" = 0 ] && sed -i "s|^config/version=.*|config/version=\"$ver\"|; s|^config/build=.*|config/build=$build|" "$PROJ"
if [ "$noexp" = 0 ]; then
  tools/export.sh all || { echo "EXPORT FEHLER"; exit 1; }
fi
mkdir -p "$out"
declare -A src=( [linux]="$EXP/linux/ProcWorld.x86_64" [windows]="$EXP/windows/ProcWorld.exe" [mac]="$EXP/mac/ProcWorld.zip" )
files=""; assets=()
for p in windows linux mac; do
  f=${src[$p]}; [ -s "$f" ] || { echo "Datei fehlt: $f"; exit 1; }
  name="ProcWorld-$build-$(basename "$f")"; cp -f "$f" "$out/$name"
  sha=$(sha256sum "$out/$name" | cut -d' ' -f1); size=$(stat -c %s "$out/$name")
  files="$files${files:+,}\"$p\":{\"url\":\"$base/$name\",\"sha256\":\"$sha\",\"size\":$size}"
  assets+=("$out/$name")
done
python3 - "$out/latest.json" "$build" "$ver" "$notes" "$proto" "{$files}" <<'PY'
import json, sys
p, build, ver, notes, proto, files = sys.argv[1:7]
json.dump({"build": int(build), "version": ver, "notes": notes, "min_protocol": int(proto), "files": json.loads(files)}, open(p, "w"), indent=1, ensure_ascii=False)
PY
echo "latest.json: Build $build Version $ver -> $out/latest.json"
if [ "$dry" = 1 ]; then echo "TROCKENLAUF: kein Release, project.godot unveraendert"; exit 0; fi
if [ "$nogh" = 1 ]; then echo "OHNE GH: project.godot auf Build $build / $ver gesetzt, kein Release"; exit 0; fi
gh release create "b$build" "${assets[@]}" "$out/latest.json" --repo "$repo" --title "ProcWorld $ver (Build $build)" --notes "${notes:-Build $build}" || { echo "GH-RELEASE FEHLER"; exit 1; }
echo "RELEASE b$build OK (noch committen: project.godot)"
