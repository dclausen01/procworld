#!/usr/bin/env bash
# T428: Waechter fuer den Nachtlauf. Still (keine Ausgabe, rc 0), solange modules.json im Server-Repo UND beim laufenden Hub passen;
# sonst eine Meldung mit den IDs und rc 1. Nur lesend. Aufruf: tools/catalog_watch.sh [modules.json ...]
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
[ $# -gt 0 ] || set -- /root/Projekte/procworld-server/modules.json /opt/procworld-server/modules.json
rc=0
for f in "$@"; do
  if ! out=$(tools/modules_check.sh "$f" 2>&1); then
    echo "KATALOG ROT: $f (Stand $(git rev-parse --short HEAD 2>/dev/null))"
    printf '%s\n' "$out" | grep -E "FAIL|SCRIPT|Parse"
    rc=1
  fi
done
exit $rc
