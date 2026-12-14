#!/usr/bin/env bats

setup() {
  set -e
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  export HOME="$WORK/home"; mkdir -p "$HOME"
  export DOTFILES_ROOT="$BATS_TEST_DIRNAME/.."
  export DRY_RUN=false NO_CHSH=true ASSUME_YES=true
  export BACKUP_DIR="$WORK/backups"
}

teardown() { rm -rf "$WORK"; }

@test "zsh creates zshrc from template when missing" {
  run bash "$DOTFILES_ROOT/scripts/zsh.sh"
  [ "$status" -eq 0 ]
  grep -q '>>> dotfiles >>>' "$HOME/.zshrc"
  ! grep -q 'oh-my-zsh.sh' "$HOME/.zshrc"
}

@test "zsh cleans legacy lines and keeps user lines" {
  printf 'ZSH_ENV_PATH="/x"\nsource "${ZSH_ENV_PATH}/aliases"\nexport MINE=1\n' > "$HOME/.zshrc"
  bash "$DOTFILES_ROOT/scripts/zsh.sh"
  grep -q 'export MINE=1' "$HOME/.zshrc"
  [ "$(grep -c 'ZSH_ENV_PATH=' "$HOME/.zshrc")" = "1" ]
}

@test "zsh is idempotent" {
  bash "$DOTFILES_ROOT/scripts/zsh.sh"
  before="$(cksum < "$HOME/.zshrc")"
  [[ "$(bash "$DOTFILES_ROOT/scripts/zsh.sh")" == *"zsh: unchanged"* ]]
  [ "$(cksum < "$HOME/.zshrc")" = "$before" ]
}

@test "zsh edits symlink target and keeps the link" {
  printf 'export MINE=1\n' > "$HOME/real-zshrc"
  ln -s "$HOME/real-zshrc" "$HOME/.zshrc"
  bash "$DOTFILES_ROOT/scripts/zsh.sh"
  [ -L "$HOME/.zshrc" ]
  grep -q '>>> dotfiles >>>' "$HOME/real-zshrc"
}

@test "zsh refuses symlink pointing outside HOME" {
  printf 'x\n' > "$WORK/outside"
  ln -s "$WORK/outside" "$HOME/.zshrc"
  run bash "$DOTFILES_ROOT/scripts/zsh.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"outside"* ]]
}

@test "zsh refuses dangling symlink" {
  ln -s "$HOME/nope" "$HOME/.zshrc"
  run bash "$DOTFILES_ROOT/scripts/zsh.sh"
  [ "$status" -eq 1 ]
}

@test "zsh moves old backups into BACKUP_DIR" {
  printf 'x\n' > "$HOME/.zshrc.bak"
  bash "$DOTFILES_ROOT/scripts/zsh.sh"
  [ ! -e "$HOME/.zshrc.bak" ]
  [ -n "$(find "$BACKUP_DIR" -name '.zshrc.bak' 2>/dev/null)" ]
}

@test "zsh dry-run shows diff and writes nothing" {
  printf 'export MINE=1\n' > "$HOME/.zshrc"
  DRY_RUN=true run bash "$DOTFILES_ROOT/scripts/zsh.sh"
  [[ "$output" == *"+++"* ]]
  ! grep -q '>>> dotfiles >>>' "$HOME/.zshrc"
}

@test "zsh refuses a symlink target that escapes HOME via dot-dot" {
  printf 'x\n' > "$WORK/outside"
  ln -s "../outside" "$HOME/.zshrc"
  run bash "$DOTFILES_ROOT/scripts/zsh.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"outside HOME"* ]]
  [ "$(cat "$WORK/outside")" = "x" ]
}
