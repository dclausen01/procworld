#!/usr/bin/env bash
# T252: Release bauen. Aufruf: tools/release.sh [--dry-run] [--no-gh] [--no-export] [--notes TEXT] [--version X.Y.Z] [--build N] [--out DIR] [--base-url URL] [--repo OWNER/REPO]
#  - exportiert (ausser --no-export) Linux/Windows/macOS, erhoeht config/version (Patch) und config/build in project.godot
#  - packt je Plattform ein Paket (T253): ProcWorld-<build>-windows.zip (exe + 2 Starter), -linux.tar.gz (Programm + start.sh), -mac.zip (Export-ZIP + ProcWorld-Update.command, T430)
#  - schreibt <out>/latest.json {build, version, notes, min_protocol, files:{windows|linux|mac:{url,sha256,size}}}
#  - legt ein GitHub-Release b<build> mit Paketen und latest.json an (ausser --dry-run)
# Vor dem Release laufen lassen (nicht blockierend, hier nicht aufgerufen): tools/test.sh && tools/img_checks.sh
# T428: bricht ab, wenn modules.json des Hubs (PW_MODULES, Standard: Server-Repo) nicht zum frischen Export passt (auch im Trockenlauf).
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
# T428: Bremse vor allem anderen (auch vor project.godot): der Hub-Katalog muss zu diesem Stand passen, sonst lehnt der Hub neue Teile ab.
if ! cat_out=$(tools/modules_check.sh ${PW_MODULES:+"$PW_MODULES"} 2>&1); then
  printf '%s\n' "$cat_out" | grep -E "FAIL|SCRIPT|Parse"
  echo "RELEASE ABGEBROCHEN: modules.json des Hubs ist veraltet (IDs siehe oben). Neu exportieren (tools/export_modules.gd), ins Server-Repo committen, tools/deploy_hub.sh."
  exit 1
fi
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
# T253: je Plattform EIN Paket mit eindeutigem Namen (ProcWorld-<build>-<plattform>.<endung>):
#  windows: ZIP mit ProcWorld.exe, ProcWorld-Start.bat, ProcWorld-OpenGL.bat; linux: tar.gz mit ProcWorld.x86_64 und start.sh; mac: die ZIP aus dem Export.
#  Vorher hiess das Asset "ProcWorld-$build-$(basename Datei)" (ProcWorld-2921-ProcWorld.exe) und die Starter fehlten im Release.
declare -A members=( [windows]="ProcWorld.exe ProcWorld-Start.bat ProcWorld-OpenGL.bat" [linux]="ProcWorld.x86_64 start.sh" [mac]="ProcWorld.zip" )
declare -A ext=( [windows]="zip" [linux]="tar.gz" [mac]="zip" )
files=""; assets=()
for p in windows linux mac; do
  for m in ${members[$p]}; do [ -s "$EXP/$p/$m" ] || { echo "Datei fehlt: $EXP/$p/$m"; exit 1; }; done
  name="ProcWorld-$build-$p.${ext[$p]}"; rm -f "$out/$name"
  case "$p" in
    mac) cp -f "$EXP/mac/ProcWorld.zip" "$out/$name"   # T430: Export-ZIP plus ProcWorld-Update.command (ausfuehrbar) fuer "Beenden und ersetzen"
         python3 - "$out/$name" tools/mac/ProcWorld-Update.command <<'PY' || { echo "Paket mac FEHLER"; exit 1; }
import sys, zipfile
dst, src = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dst, "a", zipfile.ZIP_DEFLATED) as z:
    zi = zipfile.ZipInfo("ProcWorld-Update.command", (2026, 12, 15, 0, 0, 0))
    zi.external_attr = (0o100755) << 16
    zi.compress_type = zipfile.ZIP_DEFLATED
    z.writestr(zi, open(src, "rb").read())
PY
         ;;
    *) python3 - "$out/$name" "$EXP/$p" ${members[$p]} <<'PY' || { echo "Paket $p FEHLER"; exit 1; }
import os, sys, tarfile, zipfile
dst, src, names = sys.argv[1], sys.argv[2], sys.argv[3:]
if dst.endswith(".zip"):
    with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as z:
        for n in names:
            z.write(os.path.join(src, n), n)
else:
    with tarfile.open(dst, "w:gz") as t:
        for n in names:
            ti = t.gettarinfo(os.path.join(src, n), n)
            ti.mode = 0o755 if n in ("ProcWorld.x86_64", "start.sh") else 0o644
            ti.uid = ti.gid = 0; ti.uname = ti.gname = ""
            with open(os.path.join(src, n), "rb") as f:
                t.addfile(ti, f)
PY
    ;;
  esac
  sha=$(sha256sum "$out/$name" | cut -d' ' -f1); size=$(stat -c %s "$out/$name")
  files="$files${files:+,}\"$p\":{\"url\":\"$base/$name\",\"sha256\":\"$sha\",\"size\":$size}"
  assets+=("$out/$name")
done
# T253: Selbstpruefung der Pakete (auch im Trockenlauf): Namen eindeutig, "ProcWorld-" genau einmal, Inhalt vollstaendig
python3 - "${assets[@]}" <<'PY' || { echo "PAKETPRUEFUNG ROT"; exit 1; }
import os, sys, tarfile, zipfile
names = [os.path.basename(a) for a in sys.argv[1:]]
bad = []
if len(set(names)) != len(names): bad.append("Namen doppelt")
for a in sys.argv[1:]:
    n = os.path.basename(a)
    if n.count("ProcWorld-") != 1: bad.append(f"{n}: 'ProcWorld-' nicht genau einmal")
    if n.endswith("-windows.zip"):
        inner = sorted(zipfile.ZipFile(a).namelist())
        if inner != sorted(["ProcWorld.exe", "ProcWorld-Start.bat", "ProcWorld-OpenGL.bat"]): bad.append(f"{n}: Inhalt {inner}")
    elif n.endswith("-linux.tar.gz"):
        inner = sorted(tarfile.open(a).getnames())
        if inner != sorted(["ProcWorld.x86_64", "start.sh"]): bad.append(f"{n}: Inhalt {inner}")
    print(f"PAKET {n} {os.path.getsize(a)} Bytes")
if bad:
    print("PAKETFEHLER: " + "; ".join(bad)); sys.exit(1)
PY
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
# T392: lokal nur die letzten Builds behalten - GitHub ist das Archiv (Dennis, 09.12.2026).
python3 "$(dirname "$0")/release_cleanup.py" "$out" --require-gh || true
