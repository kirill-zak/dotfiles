#!/usr/bin/env bats

setup() {
  set -e
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  export HOME="$WORK/home"; mkdir -p "$HOME/.ssh"
  export DOTFILES_ROOT="$BATS_TEST_DIRNAME/.."
  export DRY_RUN=false BACKUP_DIR="$WORK/backups"
  mode() { stat -c '%a' "$1" 2>/dev/null || stat -f '%Lp' "$1"; }
}

teardown() { rm -rf "$WORK"; }

@test "ssh tightens directory and key modes" {
  printf 'k' > "$HOME/.ssh/id_ed25519"; chmod 644 "$HOME/.ssh/id_ed25519"
  chmod 755 "$HOME/.ssh"
  bash "$DOTFILES_ROOT/scripts/ssh.sh"
  [ "$(mode "$HOME/.ssh")" = "700" ]
  [ "$(mode "$HOME/.ssh/id_ed25519")" = "600" ]
}

@test "ssh installs config with backup" {
  printf 'Host *\n  ForwardAgent yes\n' > "$HOME/.ssh/config"; chmod 600 "$HOME/.ssh/config"
  bash "$DOTFILES_ROOT/scripts/ssh.sh"
  cmp -s "$DOTFILES_ROOT/config/ssh/config" "$HOME/.ssh/config"
  [ -n "$(find "$BACKUP_DIR" -name config 2>/dev/null)" ]
}

@test "ssh warns when signing key is missing" {
  [[ "$(bash "$DOTFILES_ROOT/scripts/ssh.sh" 2>&1)" == *"id_ed25519_dotfiles_signing"* ]]
}

@test "ssh does not create keys" {
  bash "$DOTFILES_ROOT/scripts/ssh.sh"
  [ ! -e "$HOME/.ssh/id_ed25519_dotfiles_signing" ]
}

@test "ssh is idempotent" {
  bash "$DOTFILES_ROOT/scripts/ssh.sh" >/dev/null
  [[ "$(bash "$DOTFILES_ROOT/scripts/ssh.sh" 2>&1)" == *"ssh: unchanged"* ]]
}
