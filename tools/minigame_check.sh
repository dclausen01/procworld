#!/usr/bin/env bash
# T470: Paket enthaelt das Mini-Spiel; Stein und Dialog im Spiel (mit Bild). Exit 1 bei FAIL.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
RC=0
tmp=$(mktemp -d "${TMPDIR:-/tmp}/minigame.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/probe.gd" <<'GD'
extends SceneTree
func _initialize() -> void:
	var s := FileAccess.get_file_as_string("res://extras/minigame/dungeon_des_grauens.html")
	var kb := s.to_utf8_buffer().size() / 1000.0
	var ok := s.begins_with("<!DOCTYPE html>") and absf(kb - 46.7) <= 1.0
	print("CHECK Paket (.pck) enthaelt das Mini-Spiel ", "OK " if ok else "FAIL ", "%.1f KB" % kb)
	quit(0 if ok else 1)
GD
timeout 600 godot --headless --path . --export-pack "$(sed -n 's/^name="\(.*\)"/\1/p' export_presets.cfg | head -1)" "$tmp/spiel.pck" >"$tmp/export.log" 2>&1
( cd "$tmp" && timeout 120 godot --headless --main-pack "$tmp/spiel.pck" --script "$tmp/probe.gd" 2>&1 ) | grep CHECK | tee "$tmp/pck.log"
grep -q "enthaelt das Mini-Spiel OK" "$tmp/pck.log" || { echo "PCK-PRUEFUNG ROT"; RC=1; }
exec 9>"${PW_RENDER_LOCK:-${TMPDIR:-/tmp}/procworld-render.lock}"; flock 9
out=$(timeout 900 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 --script res://tools/minigame_check.gd 2>&1); rc=$?
echo "godot rc=$rc"; [ "$rc" -eq 0 ] || tail -n 25 <<<"$out" | cut -c1-200
printf '%s\n' "$out" | grep -E "CHECK|ZUSAMMENFASSUNG|SCRIPT ERROR|Parse Error|^ERROR"
grep -qE "SCRIPT ERROR|Parse Error" <<<"$out" && RC=1   # Here-String: "printf | grep -q" scheitert unter pipefail bei grosser Ausgabe
{ [ "$rc" -eq 0 ] && grep -q ZUSAMMENFASSUNG <<<"$out" && ! grep -q "^CHECK.*FAIL" <<<"$out"; } || RC=1
[ "$RC" -eq 0 ] || { echo "MINIGAME ROT"; exit 1; }
echo "MINIGAME OK"
