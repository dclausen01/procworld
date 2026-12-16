#!/usr/bin/env bash
# T455: Update-Suche und Download im Pausenmenue (pausierter Baum). Echter Weg: Welt, Esc, Optionen, Mausklicks. Exit 1 bei FAIL.
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" && exec python3 tools/updater_pause_check.py "$@"
