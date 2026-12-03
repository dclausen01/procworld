#!/usr/bin/env bash
# T31: Export nach export/ (gitignoriert). Aufruf: tools/export.sh [linux|windows|mac|all]
# Braucht die Export-Templates fuer die Godot-Version (Editor -> Verwalten oder .tpz entpacken
# nach ~/.local/share/godot/export_templates/<version>/ bzw. ~/Library/Application Support/Godot/export_templates/<version>/).
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
which_=${1:-all}
godot --headless --path . --import >/dev/null 2>&1 || true
rc=0
export_one() { # preset-name  ausgabedatei
  mkdir -p "$(dirname "$2")"
  out=$(godot --headless --path . --export-release "$1" "$2" 2>&1)
  if printf '%s\n' "$out" | grep -qE "ERROR|SCRIPT ERROR" && ! [ -s "$2" ]; then
    printf '%s\n' "$out" | grep -E "ERROR" | head -5
    echo "EXPORT $1 FEHLER"; rc=1
  elif [ ! -s "$2" ]; then
    printf '%s\n' "$out" | tail -5; echo "EXPORT $1 FEHLER (keine Datei)"; rc=1
  else
    printf '%s\n' "$out" | grep -E "ERROR|WARNING" | grep -v "leaked\|still in use" | head -5
    echo "EXPORT $1 OK -> $2 ($(du -h "$2" | cut -f1))"
  fi
}
case "$which_" in linux|all) export_one "Linux x86_64" export/linux/ProcWorld.x86_64;; esac
case "$which_" in windows|all) export_one "Windows x86_64" export/windows/ProcWorld.exe
  # T235: zweite Startdatei ohne Vulkan (Intel UHD: Treiberausfall "Vulkan device was lost"). CRLF, damit cmd.exe sie sicher liest.
  if [ -s export/windows/ProcWorld.exe ]; then
    printf '%s\r\n' '@echo off' 'rem ProcWorld ohne Vulkan starten (OpenGL). Bei Grafikabsturz diese Datei benutzen.' 'cd /d "%~dp0"' \
      'start "" /wait ProcWorld.exe --rendering-method gl_compatibility --rendering-driver opengl3 %*' \
      'if errorlevel 1 echo ProcWorld wurde mit Fehlercode %errorlevel% beendet. Der Spielstand wurde zuletzt beim Speichern gesichert.& pause' > export/windows/ProcWorld-OpenGL.bat
    echo "EXPORT ProcWorld-OpenGL.bat OK -> export/windows/ProcWorld-OpenGL.bat"
  fi;; esac
case "$which_" in mac|all) export_one "macOS" export/mac/ProcWorld.zip;; esac
# T252: Starter neben die Programme (Stufe 2); .bat mit CRLF
[ -s export/linux/ProcWorld.x86_64 ] && cp -f tools/start/start.sh export/linux/start.sh && chmod +x export/linux/start.sh
[ -s export/windows/ProcWorld.exe ] && sed 's/$/\r/' tools/start/ProcWorld-Start.bat > export/windows/ProcWorld-Start.bat
exit $rc
