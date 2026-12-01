#!/usr/bin/env bash
# T178: Rehe am Wasser - derselbe Kopflauf (tools/deer_check.gd) gegen den alten Stand (Worktree von DEER_OLD, Vorgabe ba1228c = letzter Stand vor T178) und den
# Arbeitsstand. Hauptkriterium (Nachtrag): 300 s ohne Spieler (500 m weg) - Drift des mittleren Uferabstands (letzte minus erste Minute) hoechstens 2 m,
# kein Reh mit den letzten 120 s ganz in 10 m vom Ufer, und der alte Stand ist dabei messbar schlechter. Zusatz: 20 s untaetig, Uferabstand, Flucht wie T153.
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export GODOT_SILENCE_ROOT_WARNING=1
godot --headless --path . --import >/dev/null 2>&1 || true
W=$(mktemp -d)/alt
cleanup() { git worktree remove --force "$W" >/dev/null 2>&1; }
trap cleanup EXIT
git worktree add -q "$W" "${DEER_OLD:-ba1228c}" || exit 1
cp tools/deer_check.gd "$W/tools/deer_check.gd"
(cd "$W" && godot --headless --path . --import >/dev/null 2>&1)
old=$(cd "$W" && timeout 600 godot --headless --path . --audio-driver Dummy --script res://tools/deer_check.gd 2>&1)
new=$(timeout 600 godot --headless --path . --audio-driver Dummy --script res://tools/deer_check.gd 2>&1)
echo "== alter Stand ($(git rev-parse --short "${DEER_OLD:-ba1228c}"), wildlife.gd wie vor T178)"
printf '%s\n' "$old" | grep -E "METRIC|SCRIPT ERROR|Parse Error"
echo "== neuer Stand (Arbeitskopie)"
printf '%s\n' "$new" | grep -E "METRIC|CHECK|SCRIPT ERROR|Parse Error"
python3 - "$old" "$new" <<'PY'
import re, sys
def res(t):
    m = re.search(r"RESULT stuck=(\d+) mean=([\d.]+) drift=([\d.]+) away_stuck=(\d+) away_mean=([\d.]+) near=([\d.]+)", t)
    m2 = re.search(r"RESULT2 trig=(\w+) fled=([\d.]+)", t)
    m3 = re.search(r"RESULT3 drift=([-\d.]+) swing=([\d.]+) stuck=(\d+) start=([\d.]+) end=([\d.]+)", t)
    idle[t] = m3 and {"drift": float(m3[1]), "swing": float(m3[2]), "stuck": int(m3[3]), "start": float(m3[4]), "end": float(m3[5])}
    return (m and {"stuck": int(m[1]), "mean": float(m[2]), "drift": float(m[3]), "away_stuck": int(m[4]), "away_mean": float(m[5]), "near": float(m[6])}), (m2 and {"trig": m2[1] == "true", "fled": float(m2[2])})
idle = {}
o, o2 = res(sys.argv[1]); n, n2 = res(sys.argv[2])
oi, ni = idle[sys.argv[1]], idle[sys.argv[2]]
bad = 0
def check(name, ok, val=""):
    global bad
    print("CHECK %s %s %s" % (name, "OK" if ok else "FAIL", val))
    bad += 0 if ok else 1
if not (o and n and n2 and oi and ni):
    print("CHECK Laeufe vollstaendig FAIL alt %s neu %s" % (bool(o and oi), bool(n and ni))); sys.exit(1)
print("METRIC vergleich ohne Spieler (300 s): mittlerer Uferabstand erste/letzte Minute alt %.1f/%.1f m (Drift %+.1f, Einzelausschlag %.1f) / neu %.1f/%.1f m (Drift %+.1f, Einzelausschlag %.1f); Rehe mit den letzten 120 s ganz in 10 m vom Ufer alt %d / neu %d" % (oi["start"], oi["end"], oi["drift"], oi["swing"], ni["start"], ni["end"], ni["drift"], ni["swing"], oi["stuck"], ni["stuck"]))
check("Ohne Spieler: Drift des mittleren Uferabstands hoechstens 2 m (letzte minus erste Minute)", abs(ni["drift"]) <= 2.0, "%+.1f m" % ni["drift"])
check("Ohne Spieler: kein Reh mit den letzten 120 s vollstaendig innerhalb 10 m der Uferlinie", ni["stuck"] == 0, "%d" % ni["stuck"])
check("Ohne Spieler: alter Stand messbar schlechter (Rehe 120 s am Ufer mehr als neu, mittlerer Uferabstand niedriger)", oi["stuck"] > ni["stuck"] and oi["end"] < ni["end"], "alt %d Rehe / %.1f m, neu %d / %.1f m" % (oi["stuck"], oi["end"], ni["stuck"], ni["end"]))
print("METRIC vergleich zum See: untaetig am Ufer > 20 s alt %d / neu %d; mittlerer Uferabstand alt %.1f m / neu %.1f m; groesste Entfernung vom ersten Ort alt %.1f / neu %.1f m" % (o["stuck"], n["stuck"], o["mean"], n["mean"], o["drift"], n["drift"]))
print("METRIC vergleich vom See weg (Gegenprobe): untaetig alt %d / neu %d; Uferabstand alt %.1f / neu %.1f m" % (o["away_stuck"], n["away_stuck"], o["away_mean"], n["away_mean"]))
check("Zusatz: 0 Rehe laenger als 20 s untaetig innerhalb 10 m der Uferlinie (Flucht zum See)", n["stuck"] == 0, "%d" % n["stuck"])
check("Zusatz: Gegenprobe Flucht vom See weg: ebenfalls 0", n["away_stuck"] == 0, "%d" % n["away_stuck"])
check("Gegenprobe vom See weg: mittlerer Uferabstand nicht niedriger als im alten Stand", n["away_mean"] >= o["away_mean"], "%.1f -> %.1f m" % (o["away_mean"], n["away_mean"]))
check("Mittlerer Abstand zum Wasser steigt gegenueber dem alten Stand", n["mean"] > o["mean"], "%.1f -> %.1f m" % (o["mean"], n["mean"]))
check("Rehe bleiben in ihrem Revier (hoechstens 80 m vom ersten Ort)", n["drift"] <= 80.0, "%.1f m" % n["drift"])
print("METRIC zeitanteil innerhalb 10 m vom Ufer (Flucht zum See): alt %.0f %% / neu %.0f %%" % (o["near"] * 100, n["near"] * 100))
check("Weniger Zeit am Ufer als im alten Stand", n["near"] < o["near"], "%.0f %% -> %.0f %%" % (o["near"] * 100, n["near"] * 100))
check("Flucht unveraendert: Ausloesung bei 12 m, Strecke nach Pfeiltreffer wie im alten Stand (9,3 m misst bow_check)", n2["trig"] and o2 and abs(n2["fled"] - o2["fled"]) <= 0.05, "neu %.2f / alt %.2f m" % (n2["fled"], o2["fled"] if o2 else -1))
sys.exit(1 if bad else 0)
PY
rc=$?
printf '%s\n' "$out" | grep -qE "SCRIPT ERROR|Parse Error" && { echo "SCRIPT-FEHLER (Laufzeitfehler zaehlt als Fehler)"; exit 1; }   # Issue #10
[ "$rc" -eq 0 ] || { echo "DEER-CHECK ROT"; exit 1; }
echo "DEER-CHECK OK"
