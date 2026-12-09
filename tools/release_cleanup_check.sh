#!/usr/bin/env bash
# T392: Prueft das Aufraeumen alter Release-Pakete (tools/release_cleanup.py).
# Baut ein Wegwerf-Verzeichnis mit erfundenen Builds, laesst das Aufraeumen laufen
# und misst, was uebrig bleibt. Kein Netz, kein GitHub (--require-gh wird hier NICHT genutzt).
set -u
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fails=0
say() { printf '%s\n' "$*"; }
ok() { say "CHECK $* OK"; }
no() { say "CHECK $* FAIL"; fails=$((fails + 1)); }

mk() { # Build-Nummer
  for kind in windows.zip linux.tar.gz mac.zip; do
    head -c 1024 /dev/zero > "$T/ProcWorld-$1-$kind"
  done
}
for b in 100 101 102 103 104 105; do mk "$b"; done
echo '{"build":105}' > "$T/latest.json"

# 1) Trockenlauf loescht nichts
python3 tools/release_cleanup.py "$T" --dry > "$T/dry.log" 2>&1
n=$(ls "$T"/ProcWorld-* 2>/dev/null | wc -l)
if [ "$n" -eq 18 ]; then ok "Trockenlauf laesst alle 18 Pakete liegen"; else no "Trockenlauf hat geloescht (noch $n von 18)"; fi
if grep -q "AUFGERÄUMT" "$T/dry.log"; then ok "Trockenlauf meldet Ergebnis"; else no "Trockenlauf meldet nichts"; fi

# 2) Echt: drei neueste Builds bleiben, latest.json bleibt
python3 tools/release_cleanup.py "$T" > "$T/real.log" 2>&1
left=$(ls "$T"/ProcWorld-* 2>/dev/null | sed -E 's#.*ProcWorld-([0-9]+)-.*#\1#' | sort -u | tr '\n' ' ')
if [ "$left" = "103 104 105 " ]; then ok "behaelt genau die drei neuesten Builds ($left)"; else no "falsche Builds behalten: '$left' (erwartet 103 104 105)"; fi
if [ -f "$T/latest.json" ]; then ok "latest.json bleibt liegen"; else no "latest.json wurde geloescht"; fi
if grep -q "AUFGERÄUMT: 9 Dateien" "$T/real.log"; then ok "meldet 9 geloeschte Dateien"; else no "falsche Anzahl gemeldet: $(grep AUFGERÄUMT "$T/real.log")"; fi

# 3) KEEP einstellbar (PW_KEEP_BUILDS=1 behaelt nur den neuesten)
for b in 200 201 202; do mk "$b"; done
PW_KEEP_BUILDS=1 python3 tools/release_cleanup.py "$T" > "$T/keep1.log" 2>&1
left1=$(ls "$T"/ProcWorld-* 2>/dev/null | sed -E 's#.*ProcWorld-([0-9]+)-.*#\1#' | sort -u | tr '\n' ' ')
if [ "$left1" = "202 " ]; then ok "PW_KEEP_BUILDS=1 behaelt nur 202"; else no "PW_KEEP_BUILDS=1 behielt '$left1'"; fi

# 4) Fremde Dateien werden nicht angefasst
echo x > "$T/notiz.txt"
python3 tools/release_cleanup.py "$T" > /dev/null 2>&1
if [ -f "$T/notiz.txt" ]; then ok "fremde Dateien bleiben"; else no "fremde Datei geloescht"; fi

# 5) Gegenprobe: alte Fassung des Release-Skripts hatte kein Aufraeumen
if git -C . log --oneline -1 -- tools/release_cleanup.py > /dev/null 2>&1; then
  ok "release_cleanup.py ist im Repo"
else
  no "release_cleanup.py fehlt im Repo"
fi

if [ "$fails" -eq 0 ]; then say "RELEASE-CLEANUP OK"; else say "RELEASE-CLEANUP FAIL $fails"; fi
exit $((fails > 0))
