#!/usr/bin/env bash
# T428: Release-Bremse, Waechter, deploy_hub.sh (nur Kopien und Attrappe). Exit 1 bei FAIL.
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" && exec python3 tools/catalog_guard_check.py "$@"
