#!/usr/bin/env bats

setup() {
  set -e
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  export HOME="$WORK/home"; mkdir -p "$HOME"
  export DOTFILES_ROOT="$BATS_TEST_DIRNAME/.."
  export DRY_RUN=false BACKUP_DIR="$WORK/backups"
  mkdir -p "$WORK/bin"
  cat > "$WORK/bin/brew" <<'STUB'
#!/usr/bin/env bash
echo "$*" >> "$BREW_LOG"
case "$1 $2" in
  "bundle check") exit "${CHECK_RC:-1}" ;;
esac
case "$1" in
  --prefix) echo "/opt/homebrew" ;;
esac
exit 0
STUB
  chmod +x "$WORK/bin/brew"
  export PATH="$WORK/bin:$PATH"
  export BREW_LOG="$WORK/brew.log"; : > "$BREW_LOG"
}

teardown() { rm -rf "$WORK"; }

@test "brew runs bundle install when check fails" {
  CHECK_RC=1 bash "$DOTFILES_ROOT/scripts/brew.sh"
  grep -q 'bundle install' "$BREW_LOG"
}

@test "brew is a no-op when check passes" {
  CHECK_RC=0 bash "$DOTFILES_ROOT/scripts/brew.sh"
  ! grep -q 'bundle install' "$BREW_LOG"
}

@test "brew adds shellenv block once" {
  CHECK_RC=0 bash "$DOTFILES_ROOT/scripts/brew.sh"
  CHECK_RC=0 bash "$DOTFILES_ROOT/scripts/brew.sh"
  [ "$(grep -c 'brew shellenv' "$HOME/.zprofile")" = "1" ]
}

@test "brew dies with instructions when missing" {
  BASH_BIN="$(command -v bash)"
  PATH="/usr/bin:/bin" run "$BASH_BIN" "$DOTFILES_ROOT/scripts/brew.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"brew"* ]]
}
