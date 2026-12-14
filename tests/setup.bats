#!/usr/bin/env bats

setup() {
  set -e
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  export HOME="$WORK/home"; mkdir -p "$HOME"
  export DOTFILES_ROOT="$BATS_TEST_DIRNAME/.."
  export BACKUP_DIR="$WORK/backups"
}

teardown() { rm -rf "$WORK"; }

@test "setup runs config, zsh and ssh steps" {
  run bash "$DOTFILES_ROOT/scripts/setup.sh" --yes --no-chsh --skip-brew
  [ "$status" -eq 0 ]
  [ -f "$HOME/.config/bat/config" ]
  grep -q '>>> dotfiles >>>' "$HOME/.zshrc"
  grep -q 'HashKnownHosts' "$HOME/.ssh/config"
}

@test "setup is idempotent" {
  bash "$DOTFILES_ROOT/scripts/setup.sh" --yes --no-chsh --skip-brew >/dev/null
  out="$(bash "$DOTFILES_ROOT/scripts/setup.sh" --yes --no-chsh --skip-brew)"
  [[ "$out" == *"config: unchanged"* ]]
  [[ "$out" == *"zsh: unchanged"* ]]
  [[ "$out" != *"config: changed"* ]]
}

@test "setup dry-run changes nothing" {
  run bash "$DOTFILES_ROOT/scripts/setup.sh" --dry-run --yes --no-chsh --skip-brew
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.config/bat/config" ]
  [ ! -e "$HOME/.zshrc" ]
}

@test "setup fails on unknown flag" {
  run bash "$DOTFILES_ROOT/scripts/setup.sh" --bogus
  [ "$status" -ne 0 ]
  [[ "$output" == *"bogus"* ]]
}

@test "setup skips brew with --skip-brew" {
  [[ "$(bash "$DOTFILES_ROOT/scripts/setup.sh" --yes --no-chsh --skip-brew 2>&1)" != *"brew:"* ]]
}

@test "setup stops on first failing step" {
  mkdir -p "$HOME/.config/bat"
  ln -s "$WORK/x" "$HOME/.config/bat/config"
  run bash "$DOTFILES_ROOT/scripts/setup.sh" --yes --no-chsh --skip-brew
  [ "$status" -eq 1 ]
  [ ! -e "$HOME/.zshrc" ]
}

@test "setup dry-run reports planned steps" {
  out="$(bash "$DOTFILES_ROOT/scripts/setup.sh" --dry-run --yes --no-chsh --skip-brew)"
  [[ "$out" == *"config: planned"* ]]
  [[ "$out" == *"zsh: planned"* ]]
  [[ "$out" == *"ssh: planned"* ]]
}
