#!/usr/bin/env bash
#
# Shared helpers for the dotfiles installer.
#
# This file is sourced, never executed: `set -euo pipefail` belongs to each
# entrypoint so that library code stays testable in isolation.

log() {
  printf '%s\n' "$*"
}

warn() {
  printf 'warn: %s\n' "$*" >&2
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "command not found: $1"
}

run_cmd() {
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] $*"
    return 0
  fi
  log "+ $*"
  "$@"
}
