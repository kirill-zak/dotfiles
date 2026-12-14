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

# Copy a path into $BACKUP_DIR, mirroring its absolute location, at most once
# per run. A failed backup is fatal: overwriting without a copy is worse.
backup() {
  local path="$1" dest
  case " ${BACKED_UP:-} " in
    *" $path "*) return 0 ;;
  esac
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] backup $path"
    BACKED_UP="${BACKED_UP:-} $path"
    return 0
  fi
  dest="$BACKUP_DIR/${path#/}"
  mkdir -p "$(dirname "$dest")" || die "cannot create backup directory: $(dirname "$dest")"
  cp -pR "$path" "$dest" || die "cannot back up: $path"
  BACKED_UP="${BACKED_UP:-} $path"
  log "backed up: $path -> $dest"
}

# Install src at dst with mode. Writes through a temp file in the same
# directory and renames it, so dst is never observed half-written.
install_file() {
  local src="$1" dst="$2" mode="$3" tmp dir
  dir="$(dirname "$dst")"
  if [ -L "$dst" ]; then
    die "refusing to write through symlink: $dst"
  fi
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    log "unchanged: $dst"
    return 0
  fi
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] install $dst"
    return 0
  fi
  if [ -e "$dst" ]; then
    backup "$dst"
  fi
  mkdir -p "$dir" || die "cannot create directory: $dir"
  tmp="$(mktemp "$dir/.dotfiles.XXXXXX")" || die "cannot create temp file in $dir"
  cp "$src" "$tmp" || die "cannot copy $src"
  chmod "$mode" "$tmp" || die "cannot chmod $tmp"
  mv "$tmp" "$dst" || die "cannot move $tmp to $dst"
  log "installed: $dst"
}
