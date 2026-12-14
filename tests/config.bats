#!/usr/bin/env bats

setup() {
  set -e
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  export HOME="$WORK/home"; mkdir -p "$HOME"
  export DOTFILES_ROOT="$BATS_TEST_DIRNAME/.."
  export DRY_RUN=false
  export BACKUP_DIR="$WORK/backups"
}

teardown() { rm -rf "$WORK"; }

@test "config installs bat config" {
  run bash "$DOTFILES_ROOT/scripts/config.sh"
  [ "$status" -eq 0 ]
  cmp -s "$DOTFILES_ROOT/config/bat/config" "$HOME/.config/bat/config"
}

@test "config installs zsh_env files" {
  bash "$DOTFILES_ROOT/scripts/config.sh"
  cmp -s "$DOTFILES_ROOT/config/zsh_env/aliases" "$HOME/.config/zsh_env/aliases"
  cmp -s "$DOTFILES_ROOT/config/zsh_env/go" "$HOME/.config/zsh_env/go"
}

@test "config reports changed then unchanged" {
  [[ "$(bash "$DOTFILES_ROOT/scripts/config.sh")" == *"config: changed"* ]]
  [[ "$(bash "$DOTFILES_ROOT/scripts/config.sh")" == *"config: unchanged"* ]]
}

@test "config fails clearly when target is a symlink" {
  mkdir -p "$HOME/.config/bat"
  ln -s "$WORK/elsewhere" "$HOME/.config/bat/config"
  run bash "$DOTFILES_ROOT/scripts/config.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"symlink"* ]]
}

@test "config under DRY_RUN writes nothing" {
  DRY_RUN=true run bash "$DOTFILES_ROOT/scripts/config.sh"
  [ ! -e "$HOME/.config/bat/config" ]
}
