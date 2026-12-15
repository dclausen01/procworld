#!/usr/bin/env bash
# T445: Mac-Updater: Fortschritt ohne Content-Length, Download nach user://updates/, ehrlicher Abbruch, SHA-256. Exit 1 bei FAIL.
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" && exec python3 tools/updater_progress_check.py "$@"
