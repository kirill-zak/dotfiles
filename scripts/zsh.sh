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
planned=false
ZSHRC="${HOME}/.zshrc"

# Login shell from the user record: $SHELL is only the shell that started this
# process, not necessarily the one the user logs in with.
_login_shell() {
  if [ "$(uname)" = "Darwin" ] && command -v dscl >/dev/null 2>&1; then
    dscl . -read "$HOME" UserShell 2>/dev/null | awk '{print $2}'
  else
    printf '%s\n' "${SHELL:-}"
  fi
}

# Follow a symlinked profile so the link survives; refuse anything unsafe.
# `..` is collapsed before the containment check, otherwise `../outside` would
# pass a purely lexical prefix test.
if [ -L "$ZSHRC" ]; then
  target="$(readlink "$ZSHRC")"
  case "$target" in
    /*) ;;
    *) target="$(dirname "$ZSHRC")/${target}" ;;
  esac
  target="$(_clean_path "$target")"
  if [ ! -e "$target" ]; then
    die "dangling symlink: $ZSHRC -> $target"
  fi
  if [ -L "$target" ]; then
    die "nested symlink: $ZSHRC -> $target"
  fi
  home_real="$(_physical_path "$HOME")" || die "cannot resolve HOME: $HOME"
  target_real="$(_physical_path "$target")" || die "cannot resolve symlink target: $target"
  case "$target_real" in
    "$home_real"/*) ;;
    *) die "symlink target outside HOME: $target_real" ;;
  esac
  ZSHRC="$target"
fi

if [ ! -e "$ZSHRC" ]; then
  out="$(install_file "${DOTFILES_ROOT}/config/zshrc.template" "$ZSHRC" 644)"
  printf '%s\n' "$out"
  case "$out" in
    *"installed:"*) changed=true ;;
    *"[dry-run]"*) planned=true ;;
  esac
else
  out="$(remove_legacy "$ZSHRC")"
  printf '%s\n' "$out"
  case "$out" in
    *"removed "*) changed=true ;;
    *"[dry-run]"*) planned=true ;;
  esac
  out="$(ensure_block "$ZSHRC" "$BLOCK_CONTENT")"
  printf '%s\n' "$out"
  case "$out" in
    *"updated block"*) changed=true ;;
    *"[dry-run]"*) planned=true ;;
  esac
fi

# Old `.zshrc.bak` files carry the same secrets as the profile: move them into
# the backup directory instead of leaving them behind in $HOME.
for old in "${HOME}/.zshrc.bak" "${HOME}/.zshrc.bak."*; do
  [ -e "$old" ] || continue
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] move $old to $BACKUP_DIR"
    planned=true
  else
    mkdir -p "$BACKUP_DIR" || die "cannot create backup directory: $BACKUP_DIR"
    mv "$old" "$BACKUP_DIR/$(basename "$old")" || die "cannot move $old"
    log "moved $old to $BACKUP_DIR"
  fi
  changed=true
done

if [ "$NO_CHSH" != true ]; then
  # /bin/zsh is always in /etc/shells; a Homebrew zsh may not be, and chsh
  # rejects shells that are not listed there.
  zsh_path=""
  for cand in /bin/zsh "$(command -v zsh || true)"; do
    [ -n "$cand" ] && [ -x "$cand" ] || continue
    if [ -r /etc/shells ] && ! grep -Fxq "$cand" /etc/shells; then
      continue
    fi
    zsh_path="$cand"
    break
  done
  if [ -z "$zsh_path" ]; then
    warn "no zsh listed in /etc/shells; skipping chsh"
  elif [ "$(basename "$(_login_shell)")" = "zsh" ]; then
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
      if [ "$DRY_RUN" = true ]; then
        planned=true
      else
        changed=true
      fi
    fi
  fi
fi

if [ "$changed" = true ]; then
  log "zsh: changed"
elif [ "$planned" = true ]; then
  log "zsh: planned"
else
  log "zsh: unchanged"
fi
