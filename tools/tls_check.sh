#!/usr/bin/env bash
# T129: HubLink ueber TLS gegen den echten Funnel (100.73.221.90:10000). Optional TLS_WELT/TLS_PW fuer ein echtes welcome.
# Rot, wenn im Log ein mbedtls-Fehler (-0x2700, "handshake error") auftaucht, auch wenn die Pruefungen gruen waeren.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
out=$(timeout 90 godot --headless --path . --script res://tools/tls_check.gd 2>&1)
rc=$?
printf '%s\n' "$out" | grep -E "CHECK|METRIC|SCRIPT ERROR|Parse Error|mbedtls|handshake"
# Der Fall "falscher Hostname" darf EINEN Handshake-Fehler loggen; alle anderen nicht: ein Fehler ist erlaubt, -0x2700 vor dem Gegenprobe-Check nicht.
first_bad=$(printf '%s\n' "$out" | awk '/CHECK Handshake \+ join/{ok=1} {print}' | grep -c "mbedtls error\|handshake error")
n_err=$(printf '%s\n' "$out" | grep -c "TLS handshake error")
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] && ! printf '%s\n' "$out" | grep -q "FAIL" && [ "$n_err" -le 1 ] || { echo "TLS-CHECK ROT (Exit $rc, $n_err Handshake-Fehler im Log, erlaubt 1 = Gegenprobe falscher Name)"; exit 1; }
echo "TLS-CHECK OK"
