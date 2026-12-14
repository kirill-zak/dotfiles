#!/usr/bin/env bash
#
# Install the config files owned by this repository.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

: "${DOTFILES_ROOT:?DOTFILES_ROOT is not set}"
BACKUP_DIR="${BACKUP_DIR:-$HOME/.local/state/dotfiles/backups/$(date -u +%Y%m%dT%H%M%SZ)}"

changed=false
planned=false

# Install one file and remember whether it actually changed.
install_config() {
  local src="$1" dst="$2" mode="$3" out
  out="$(install_file "$src" "$dst" "$mode")"
  printf '%s\n' "$out"
  case "$out" in
    *"installed:"*) changed=true ;;
    *"[dry-run]"*) planned=true ;;
  esac
}

install_config "${DOTFILES_ROOT}/config/bat/config" "${HOME}/.config/bat/config" 644
install_config "${DOTFILES_ROOT}/config/zsh_env/aliases" "${HOME}/.config/zsh_env/aliases" 644
install_config "${DOTFILES_ROOT}/config/zsh_env/go" "${HOME}/.config/zsh_env/go" 644

if [ "$changed" = true ]; then
  log "config: changed"
elif [ "$planned" = true ]; then
  log "config: planned"
else
  log "config: unchanged"
fi
