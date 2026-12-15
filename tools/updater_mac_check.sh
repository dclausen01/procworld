#!/usr/bin/env bash
# T430: Mac-Update aus der App (ProcWorld-Update.command, Knopf "Beenden und ersetzen"). Exit 1 bei FAIL. Optional: --tree PFAD (Gegenprobe an anderem Stand).
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" && exec python3 tools/updater_mac_check.py "$@"
