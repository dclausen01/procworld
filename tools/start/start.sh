#!/usr/bin/env bash
# T252 Stufe 2: Starter. Ersetzt das Spiel NUR, wenn <Programm>.new da ist UND seine SHA-256 zur Datei .new.sha256 passt
# (die das Spiel aus latest.json schreibt). Die alte Datei bleibt als .bak. Danach startet das Spiel. Spielstaende (user://) bleiben unberuehrt.
cd "$(dirname "$0")" || exit 1
BIN=${PW_BIN:-ProcWorld.x86_64}
if [ -f "$BIN.new" ]; then
  want=$(tr -d ' \r\n' < "$BIN.new.sha256" 2>/dev/null | tr 'A-F' 'a-f')
  have=$(sha256sum "$BIN.new" | cut -d' ' -f1)
  if [ -n "$want" ] && [ "$want" = "$have" ]; then
    if [ -f "$BIN" ]; then mv -f "$BIN" "$BIN.bak" || { echo "Update NICHT eingespielt: $BIN nicht verschiebbar"; exec "./$BIN" "$@"; }; fi
    if mv -f "$BIN.new" "$BIN"; then
      chmod +x "$BIN"; rm -f "$BIN.new.sha256"; echo "Update eingespielt (alte Fassung: $BIN.bak)"
    else
      [ -f "$BIN.bak" ] && mv -f "$BIN.bak" "$BIN"; echo "Update NICHT eingespielt: Austausch fehlgeschlagen, alte Fassung zurueck"
    fi
  else
    echo "Update NICHT eingespielt: Pruefsumme stimmt nicht (erwartet ${want:-fehlt}, Datei $have). $BIN.new bleibt liegen, geloescht werden darf sie von Hand."
  fi
fi
exec "./$BIN" "$@"
