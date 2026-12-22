#!/bin/bash
# T430: ProcWorld auf macOS aus der App heraus ersetzen. Wird mit der geladenen Paket-ZIP mitgeliefert (nur ausfuehrbar machen).
# Aufruf: von der App ueber ProcWorld-Update.conf (zip=, sha256=, app=, pid=) oder von Hand: ProcWorld-Update.command ZIP SHA256 APP [PID]
# Ablauf: Pruefsumme -> entpacken nach <App>.new -> warten bis die App beendet ist -> alte App nach <App>.old -> neue an ihre Stelle
#         -> Quarantaene entfernen -> neue App starten und 20 s beobachten (Absturz: alte App zurueck).
# Fasst nur Programmdateien an, nie den Spielstand (app_userdata). Kein stilles sudo: ist das Ziel nicht schreibbar, fragt osascript.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SELF="$HERE/$(basename "$0")"
CONF=${PW_UPDATE_CONF:-$HERE/ProcWorld-Update.conf}
WATCH_S=${PW_UPDATE_WATCH_S:-20}
ZIP=""; SHA=""; APP=""; PID=""
if [ -f "$CONF" ]; then
  while IFS== read -r k v; do
    case "$k" in zip) ZIP=$v;; sha256) SHA=$v;; app) APP=$v;; pid) PID=$v;; esac
  done < "$CONF"
fi
[ $# -ge 1 ] && ZIP=$1
[ $# -ge 2 ] && SHA=$2
[ $# -ge 3 ] && APP=$3
[ $# -ge 4 ] && PID=$4
LOG="$HERE/ProcWorld-Update.log"
GLOG="$HERE/../updater.log"   # T462: Protokoll des Spiels (HERE = user://updates); nur anhaengen, wenn es das schon gibt
say() {
  echo "$*"; echo "$(date '+%F %T') $*" >> "$LOG" 2>/dev/null
  [ -f "$GLOG" ] && echo "$(date '+%F %T') replace [mac] $*" >> "$GLOG" 2>/dev/null
}
die() { say "ABBRUCH: $* - es wurde nichts veraendert."; exit 1; }

# T503: Befehl ohne Bindung an dieses Terminal ausfuehren (mit & aufrufen): eigene Sitzung ueber perl (gehoert zu macOS, setsid gibt es dort nicht), sonst nohup.
# exec: die PID bleibt, wait liefert den Code des Befehls.
detach() {
  if command -v perl >/dev/null 2>&1; then exec perl -e 'use POSIX (); $SIG{HUP} = "IGNORE"; POSIX::setsid(); exec { $ARGV[0] } @ARGV; exit 127' "$@"; fi
  exec nohup "$@"
}
# T503: Bei jedem Ende (fertig, Abbruch, Absturz) schliesst ein abgekoppelter Helfer nur das Fenster dieses Skripts: nach Erfolg
# 1,5 s spaeter, nach Abbruch oder Absturz erst nach 15 s (der Grund soll lesbar sein). Fehler, fehlendes
# Recht oder ein anderes Terminal-Programm: still. "is running" verhindert, dass Terminal.app dafuer erst startet.
TITLE="ProcWorld-Update"
close_window() {
  local rc=$? wait_s=1.5
  [ $rc -eq 0 ] || { wait_s=15; echo "Dieses Fenster schliesst sich in $wait_s s."; }
  trap '' HUP   # vor dem Abspalten: mit dem Skriptende kann das Terminal HUP schicken, bevor der Helfer seine eigene Sitzung hat
  detach /bin/sh -c 'sleep "$2"; exec osascript -e "if application \"Terminal\" is running then tell application \"Terminal\" to close (every window whose name contains \"$1\")"' sh "$TITLE" "$wait_s" </dev/null >/dev/null 2>&1 &
  disown 2>/dev/null
}
trap close_window EXIT
[ -t 1 ] && printf '\033]0;%s\007' "$TITLE"   # Fenstertitel, an dem der Helfer das Fenster erkennt

sha_of() { if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | cut -d' ' -f1; else sha256sum "$1" | cut -d' ' -f1; fi; }
# Befehle mit Rechten: schreibbar -> direkt, sonst NUR nach Abfrage ueber osascript (nie sudo)
priv() {
  local f; f=$(mktemp "${TMPDIR:-/tmp}/pw-priv.XXXXXX") || return 1
  printf '%s\n' "$1" > "$f"
  if [ -w "$(dirname "$APP")" ]; then /bin/sh "$f"; else
    osascript -e "do shell script \"/bin/sh \" & quoted form of \"$f\" with administrator privileges"
  fi
  local rc=$?; rm -f "$f"; return $rc
}
q() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

say "Start: Paket ${ZIP:-(keins)}, App ${APP:-(keine)}, PID ${PID:-(keine)}"
[ -n "$APP" ] || die "kein Ziel (app=) angegeben"
case "$APP" in *.app) ;; *) die "Ziel ist keine .app: $APP";; esac

# Wiederherstellung: eine fruehere Aktualisierung wurde nie als gelungen bestaetigt (Absturz/Abbruch) -> alte App zurueck
if [ -e "$APP.pending" ] && [ -d "$APP.old" ]; then
  say "Unbestaetigte Aktualisierung gefunden - stelle die alte Version wieder her"
  priv "rm -rf $(q "$APP") && mv $(q "$APP.old") $(q "$APP") && rm -f $(q "$APP.pending")" \
    && say "Die letzte Aktualisierung lief nicht an - die alte Version wurde wiederhergestellt." \
    || say "Wiederherstellung der alten Version fehlgeschlagen: $APP.old liegt noch da."
  [ -n "$ZIP" ] || exit 0
fi
[ -n "$ZIP" ] && [ -f "$ZIP" ] || die "Update-Datei fehlt: $ZIP"
echo "$SHA" | grep -Eiq '^[0-9a-f]{64}$' || die "keine gueltige SHA256 uebergeben"

# 1. Pruefsumme der geladenen Datei gegen latest.json (Wert aus der App)
HAVE=$(sha_of "$ZIP")
[ "$HAVE" = "$(echo "$SHA" | tr 'A-F' 'a-f')" ] || die "Pruefsumme stimmt nicht (erwartet $SHA, gefunden $HAVE)"

say "Pruefsumme stimmt"

# 2. entpacken (neben die App, sonst in den Temp-Ordner)
PARENT=$(dirname "$APP")
if [ -w "$PARENT" ]; then STAGE_ROOT="$PARENT"; else STAGE_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/pw-stage.XXXXXX"); fi
RAW="$STAGE_ROOT/.pw-update-raw"; NEW="$APP.new"; [ "$STAGE_ROOT" = "$PARENT" ] || NEW="$STAGE_ROOT/$(basename "$APP").new"
rm -rf "$RAW" "$NEW"; mkdir -p "$RAW" || die "kann nicht nach $STAGE_ROOT schreiben"
if command -v ditto >/dev/null 2>&1; then ditto -x -k "$ZIP" "$RAW" || { rm -rf "$RAW"; die "ZIP nicht entpackbar"; }
else unzip -q "$ZIP" -d "$RAW" || { rm -rf "$RAW"; die "ZIP nicht entpackbar"; }; fi
FOUND=$(find "$RAW" -maxdepth 2 -name '*.app' -type d | head -1)
[ -n "$FOUND" ] && [ -d "$FOUND/Contents/MacOS" ] || { rm -rf "$RAW"; die "im Paket steckt keine App"; }
mv "$FOUND" "$NEW" && rm -rf "$RAW" || die "kann die entpackte App nicht nach $NEW legen"
say "Entpackt nach $NEW"

# 3. warten, bis das Spiel beendet ist (hoechstens 60 s)
if [ -n "$PID" ]; then
  say "Warte auf das Ende des Spiels (PID $PID)"
  n=0; while kill -0 "$PID" 2>/dev/null; do n=$((n+1)); [ $n -gt 240 ] && { rm -rf "$NEW"; die "das Spiel (PID $PID) laeuft noch"; }; sleep 0.25; done
fi

# 4. tauschen: alt -> .old, neu -> App; schlaegt der zweite Schritt fehl, kommt die alte zurueck
priv "rm -rf $(q "$APP.old") && mv $(q "$APP") $(q "$APP.old") && { mv $(q "$NEW") $(q "$APP") || { mv $(q "$APP.old") $(q "$APP"); exit 1; }; } && : > $(q "$APP.pending")" \
  || { rm -rf "$NEW"; die "Austausch fehlgeschlagen"; }
say "Ersetzt: $APP (die alte Version liegt in $APP.old)"

# 5. Quarantaene weg (App und dieses Skript), damit weder sie noch das Skript beim naechsten Mal fragen
xattr -dr com.apple.quarantine "$APP" 2>/dev/null
rc=$?
xattr -d com.apple.quarantine "$SELF" 2>/dev/null
say "Quarantaene entfernt (xattr Code $rc; 1 = es gab keine)"

# 6. neue App starten und beobachten; Absturz innerhalb der Frist -> alte App zurueck
BIN=$(find "$APP/Contents/MacOS" -maxdepth 1 -type f -perm -u+x | head -1)
[ -n "$BIN" ] || BIN=$(find "$APP/Contents/MacOS" -maxdepth 1 -type f | head -1)
detach "$BIN" </dev/null >/dev/null 2>&1 &   # das Spiel haengt nicht am Terminal: es ueberlebt das Schliessen, und das Fenster gilt danach als frei
LP=$!
say "Neue Version gestartet (PID $LP), beobachte ${WATCH_S} s"
t=0; limit=$((WATCH_S * 4))
while [ $t -lt $limit ]; do
  if ! kill -0 "$LP" 2>/dev/null; then
    wait "$LP"; rc=$?
    if [ $rc -ne 0 ]; then
      if priv "rm -rf $(q "$APP") && mv $(q "$APP.old") $(q "$APP") && rm -f $(q "$APP.pending")"; then
        say "Die neue Version ist abgestuerzt (Code $rc) - die alte ($APP) wurde wiederhergestellt."
      else
        say "Die neue Version ist abgestuerzt (Code $rc) und die alte liess sich NICHT zurueckholen: sie liegt in $APP.old"
      fi
      exit 1
    fi
    break
  fi
  t=$((t+1)); sleep 0.25
done
disown "$LP" 2>/dev/null   # erst jetzt: vorher braucht wait den Code eines Absturzes
rm -f "$APP.pending"
say "Fertig: die neue Version laeuft. Dieses Fenster schliesst sich."
exit 0
