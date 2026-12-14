#!/usr/bin/env bash
#
# Compatibility checks for environments that ship bash 3.2 (macOS) and for
# containers without bats.

set -euo pipefail

cd "$(dirname "$0")/.."

for f in lib/*.sh scripts/*.sh tools/*.sh; do
  bash -n "$f"
done

if command -v bats >/dev/null 2>&1; then
  bats tests/
else
  echo "bats not available here; syntax checks only"
fi
