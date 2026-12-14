#!/usr/bin/env bash
#
# Manage the dotfiles block in ~/.zshrc.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

: "${DOTFILES_ROOT:?DOTFILES_ROOT is not set}"
BACKUP_DIR="${BACKUP_DIR:-$HOME/.local/state/dotfiles/backups/$(date -u +%Y%m%dT%H%M%SZ)}"
NO_CHSH="${NO_CHSH:-false}"
ASSUME_YES="${ASSUME_YES:-false}"

BLOCK_CONTENT='export ZSH_ENV_PATH="$HOME/.config/zsh_env"
source "$ZSH_ENV_PATH/aliases"
source "$ZSH_ENV_PATH/go"'

changed=false
ZSHRC="${HOME}/.zshrc"

# Follow a symlinked profile so the link survives; refuse anything unsafe.
if [ -L "$ZSHRC" ]; then
  target="$(readlink "$ZSHRC")"
  case "$target" in
    /*) ;;
    *) target="$(cd "$(dirname "$ZSHRC")" && pwd)/${target}" ;;
  esac
  if [ ! -e "$target" ]; then
    die "dangling symlink: $ZSHRC -> $target"
  fi
  case "$target" in
    "$HOME"/*) ;;
    *) die "symlink target outside HOME: $target" ;;
  esac
  ZSHRC="$target"
fi

if [ ! -e "$ZSHRC" ]; then
  out="$(install_file "${DOTFILES_ROOT}/config/zshrc.template" "$ZSHRC" 644)"
  printf '%s\n' "$out"
  case "$out" in
    *"installed:"*) changed=true ;;
  esac
else
  out="$(remove_legacy "$ZSHRC")"
  printf '%s\n' "$out"
  case "$out" in
    *"removed "*) changed=true ;;
  esac
  out="$(ensure_block "$ZSHRC" "$BLOCK_CONTENT")"
  printf '%s\n' "$out"
  case "$out" in
    *"updated block"*) changed=true ;;
  esac
fi

# Old `.zshrc.bak` files carry the same secrets as the profile: move them into
# the backup directory instead of leaving them behind in $HOME.
for old in "${HOME}/.zshrc.bak" "${HOME}/.zshrc.bak."*; do
  [ -e "$old" ] || continue
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] move $old to $BACKUP_DIR"
  else
    mkdir -p "$BACKUP_DIR" || die "cannot create backup directory: $BACKUP_DIR"
    mv "$old" "$BACKUP_DIR/$(basename "$old")" || die "cannot move $old"
    log "moved $old to $BACKUP_DIR"
  fi
  changed=true
done

if [ "$NO_CHSH" != true ]; then
  zsh_path="$(command -v zsh || true)"
  if [ -z "$zsh_path" ]; then
    warn "zsh not found; skipping chsh"
  elif [ "$(basename "${SHELL:-}")" = "zsh" ]; then
    log "login shell already zsh"
  else
    if [ "$ASSUME_YES" != true ]; then
      printf 'Change login shell to %s? [y/N] ' "$zsh_path"
      read -r answer || answer=""
      case "$answer" in
        [yY]*) ;;
        *)
          warn "skipped chsh"
          zsh_path=""
          ;;
      esac
    fi
    if [ -n "$zsh_path" ]; then
      run_cmd chsh -s "$zsh_path"
      changed=true
    fi
  fi
fi

if [ "$changed" = true ]; then
  log "zsh: changed"
else
  log "zsh: unchanged"
fi
