#!/usr/bin/env bash
#
# Run every dotfiles step. Each step is idempotent; a second run changes
# nothing and exits 0.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

DRY_RUN=false
ASSUME_YES=false
NO_CHSH=false
SKIP_BREW=false
ALLOW_UNVERIFIED=false

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=true ;;
    --yes) ASSUME_YES=true ;;
    --skip-brew) SKIP_BREW=true ;;
    --no-chsh) NO_CHSH=true ;;
    --allow-unverified) ALLOW_UNVERIFIED=true ;;
    *) die "unknown flag: $1" ;;
  esac
  shift
done

DOTFILES_ROOT="${DOTFILES_ROOT:-$(cd "${SCRIPT_DIR}/.." && pwd)}"
BACKUP_DIR="${BACKUP_DIR:-$HOME/.local/state/dotfiles/backups/$(date -u +%Y%m%dT%H%M%SZ)}"

export DOTFILES_ROOT DRY_RUN ASSUME_YES NO_CHSH ALLOW_UNVERIFIED BACKUP_DIR

log "dotfiles root: ${DOTFILES_ROOT}"
if [ "$DRY_RUN" = true ]; then
  log "mode: dry-run (nothing will be written)"
fi

bash "${SCRIPT_DIR}/config.sh"

if [ "$(uname)" = "Darwin" ] && [ "$SKIP_BREW" != true ]; then
  bash "${SCRIPT_DIR}/brew.sh"
fi

bash "${SCRIPT_DIR}/zsh.sh"
bash "${SCRIPT_DIR}/ssh.sh"

log "setup complete"
