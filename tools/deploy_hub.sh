#!/usr/bin/env bash
# T428: modules.json auf den laufenden Hub bringen. Aufruf: tools/deploy_hub.sh
#  1. Quelle gegen diesen Stand pruefen (rot: nichts kopiert, Hub laeuft weiter)
#  2. nach /opt kopieren (atomar) und die Kopie pruefen (rot: alte Datei zurueck, Hub laeuft weiter)
#  3. erst dann den Hub neu starten
# Umgebung (Pruefstand): PW_HUB_SRC, PW_HUB_DIR, PW_HUB_RESTART
set -uo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC=${PW_HUB_SRC:-/root/Projekte/procworld-server/modules.json}
DEST=${PW_HUB_DIR:-/opt/procworld-server}/modules.json
RESTART=${PW_HUB_RESTART:-systemctl restart procworld-hub.service}

tools/modules_check.sh "$SRC" || { echo "DEPLOY ABGEBROCHEN: $SRC passt nicht zum Spielstand - nichts kopiert, kein Neustart"; exit 1; }
old=""
[ -f "$DEST" ] && { old=$(mktemp); cp "$DEST" "$old"; }
install -m 644 "$SRC" "$DEST.new" && mv -f "$DEST.new" "$DEST" || { echo "DEPLOY ABGEBROCHEN: Kopieren nach $DEST fehlgeschlagen, kein Neustart"; rm -f "$DEST.new" ${old:+"$old"}; exit 1; }
if ! tools/modules_check.sh "$DEST"; then
  [ -n "$old" ] && install -m 644 "$old" "$DEST"
  rm -f ${old:+"$old"}
  echo "DEPLOY ABGEBROCHEN: Kopie $DEST ist rot - alte Datei zurueck, kein Neustart"; exit 1
fi
rm -f ${old:+"$old"}
$RESTART || { echo "DEPLOY FEHLER: Neustart fehlgeschlagen ($RESTART)"; exit 1; }
echo "DEPLOY OK: $DEST aktuell, Hub neu gestartet"
