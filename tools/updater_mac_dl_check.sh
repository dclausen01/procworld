#!/usr/bin/env bash
# T453: Mac-Download ueber curl + Protokoll user://updater.log. Kopflos. Exit 1 bei FAIL. Optional: --tree PFAD (Gegenprobe an anderem Stand).
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" && exec python3 tools/updater_mac_dl_check.py "$@"
