#!/usr/bin/env bash
#
# Install Homebrew packages from the Brewfile.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

: "${DOTFILES_ROOT:?DOTFILES_ROOT is not set}"
BACKUP_DIR="${BACKUP_DIR:-$HOME/.local/state/dotfiles/backups/$(date -u +%Y%m%dT%H%M%SZ)}"

BREWFILE="${DOTFILES_ROOT}/Brewfile"

need_cmd brew || die "brew not installed: see AGENTS.md for the manual install"

changed=false

if brew bundle check --file "$BREWFILE" >/dev/null 2>&1; then
  log "brew bundle: all packages present"
else
  run_cmd brew bundle install --file "$BREWFILE"
  changed=true
fi

# Make brew available to login shells through a managed block, never a raw
# append: re-running setup must not stack duplicates in ~/.zprofile.
brew_prefix="$(brew --prefix)"
shellenv_block="$(printf 'eval "$(%s/bin/brew shellenv)"' "$brew_prefix")"
out="$(ensure_block "${HOME}/.zprofile" "$shellenv_block")"
printf '%s\n' "$out"
case "$out" in
  *"updated block"*) changed=true ;;
esac

if [ "$changed" = true ]; then
  log "brew: changed"
else
  log "brew: unchanged"
fi
