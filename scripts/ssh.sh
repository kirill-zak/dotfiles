#!/usr/bin/env bash
#
# Tighten ~/.ssh permissions and install the managed ssh config.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

: "${DOTFILES_ROOT:?DOTFILES_ROOT is not set}"
BACKUP_DIR="${BACKUP_DIR:-$HOME/.local/state/dotfiles/backups/$(date -u +%Y%m%dT%H%M%SZ)}"

SSH_DIR="${HOME}/.ssh"
SIGNING_KEY="${SSH_DIR}/id_ed25519_dotfiles_signing"

changed=false
planned=false

# Set mode only when it differs, so a clean run reports no change.
set_mode() {
  local path="$1" mode="$2"
  [ -e "$path" ] || return 0
  [ "$(_mode_of "$path")" = "$mode" ] && return 0
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] chmod $mode $path"
    planned=true
    return 0
  fi
  chmod "$mode" "$path" || die "cannot chmod $path"
  changed=true
}

if [ ! -d "$SSH_DIR" ]; then
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] create $SSH_DIR"
    planned=true
  else
    mkdir -p "$SSH_DIR" || die "cannot create $SSH_DIR"
    changed=true
  fi
fi

set_mode "$SSH_DIR" 700

for key in "${SSH_DIR}"/id_*; do
  [ -e "$key" ] || continue
  case "$key" in
    *.pub) continue ;;
  esac
  set_mode "$key" 600
done

for known in config authorized_keys known_hosts; do
  set_mode "${SSH_DIR}/${known}" 600
done

out="$(install_file "${DOTFILES_ROOT}/config/ssh/config" "${SSH_DIR}/config" 600)"
printf '%s\n' "$out"
case "$out" in
  *"installed:"*) changed=true ;;
  *"[dry-run]"*) planned=true ;;
esac

if [ ! -e "$SIGNING_KEY" ]; then
  warn "signing key missing: ${SIGNING_KEY} (see AGENTS.md)"
fi

if [ "$changed" = true ]; then
  log "ssh: changed"
elif [ "$planned" = true ]; then
  log "ssh: planned"
else
  log "ssh: unchanged"
fi
