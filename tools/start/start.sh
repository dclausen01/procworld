#!/usr/bin/env bash
# T252 Stufe 2: Starter. Ersetzt das Spiel NUR, wenn <Programm>.new da ist UND seine SHA-256 zur Datei .new.sha256 passt
# (die das Spiel schreibt, T253: nach der Pruefung des ganzen Pakets aus latest.json). Die alte Datei bleibt als .bak. Danach startet das Spiel.
# T253: liegt auch start.sh.new bereit, wird sie mit ersetzt - aber nur, wenn ALLE vorhandenen .new-Dateien ihre Pruefsumme haben (sonst keine).
# Spielstaende (user://) bleiben unberuehrt.
cd "$(dirname "$0")" || exit 1
BIN=${PW_BIN:-ProcWorld.x86_64}
SELF=start.sh
ok_new() {   # $1 = Datei; 0 = <Datei>.new passt zu <Datei>.new.sha256
  local want have
  want=$(tr -d ' \r\n' < "$1.new.sha256" 2>/dev/null | tr 'A-F' 'a-f')
  have=$(sha256sum "$1.new" | cut -d' ' -f1)
  [ -n "$want" ] && [ "$want" = "$have" ]
}
if [ -f "$BIN.new" ]; then
  bad=""
  ok_new "$BIN" || bad="$BIN"
  if [ -z "$bad" ] && [ -f "$SELF.new" ]; then ok_new "$SELF" || bad="$SELF"; fi
  if [ -z "$bad" ]; then
    if [ -f "$BIN" ]; then mv -f "$BIN" "$BIN.bak" || { echo "Update NICHT eingespielt: $BIN nicht verschiebbar"; exec "./$BIN" "$@"; }; fi
    if mv -f "$BIN.new" "$BIN"; then
      chmod +x "$BIN"; rm -f "$BIN.new.sha256"; echo "Update eingespielt (alte Fassung: $BIN.bak)"
      # Starter selbst: mv tauscht nur den Verzeichniseintrag, die laufende bash liest weiter aus der alten Datei
      if [ -f "$SELF.new" ]; then mv -f "$SELF.new" "$SELF" && chmod +x "$SELF" && rm -f "$SELF.new.sha256" && echo "Starter erneuert"; fi
    else
      [ -f "$BIN.bak" ] && mv -f "$BIN.bak" "$BIN"; echo "Update NICHT eingespielt: Austausch fehlgeschlagen, alte Fassung zurueck"
    fi
  else
    echo "Update NICHT eingespielt: Pruefsumme stimmt nicht ($bad.new). Die .new-Dateien bleiben liegen, geloescht werden duerfen sie von Hand."
  fi
fi
exec "./$BIN" "$@"
