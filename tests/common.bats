#!/usr/bin/env bats

teardown() { rm -rf "$WORK"; }

setup() {
  set -e
  source "$BATS_TEST_DIRNAME/../lib/common.sh"
  DRY_RUN=false; BACKED_UP=""
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  BACKUP_DIR="$WORK/backups"
  SRC="$BATS_TEST_DIRNAME/fixtures/src"; mkdir -p "$(dirname "$SRC")"
  printf 'one\n' > "$SRC"
  RC="$WORK/zshrc"; printf 'autoload -U compinit; compinit\n' > "$RC"
  mode() { stat -f '%Lp' "$1" 2>/dev/null || stat -c '%a' "$1"; }
}

@test "log writes to stdout" {
  run log "hello"
  [ "$status" -eq 0 ]
  [ "$output" = "hello" ]
}

@test "warn writes to stderr with prefix" {
  run warn "careful"
  [ "$status" -eq 0 ]
  [[ "$output" == *"warn: careful"* ]]
}

@test "die exits 1 with prefix" {
  run die "boom"
  [ "$status" -eq 1 ]
  [[ "$output" == *"error: boom"* ]]
}

@test "need_cmd passes for existing command" {
  run need_cmd bash
  [ "$status" -eq 0 ]
}

@test "need_cmd dies for missing command" {
  run need_cmd definitely-not-a-command
  [ "$status" -eq 1 ]
  [[ "$output" == *"not found"* ]]
}

@test "run executes command" {
  run run_cmd touch "$WORK/ran"
  [ "$status" -eq 0 ]
  [ -f "$WORK/ran" ]
}

@test "run under DRY_RUN does not execute" {
  DRY_RUN=true
  run run_cmd touch "$WORK/not-ran"
  [ "$status" -eq 0 ]
  [ ! -f "$WORK/not-ran" ]
  [[ "$output" == *"dry-run"* ]]
}

@test "install_file creates file with mode" {
  run install_file "$SRC" "$WORK/out" 600
  [ "$status" -eq 0 ]
  [ "$(cat "$WORK/out")" = "one" ]
  [ "$(mode "$WORK/out")" = "600" ]
}

@test "install_file is a no-op when content matches" {
  install_file "$SRC" "$WORK/out" 600
  run install_file "$SRC" "$WORK/out" 600
  [[ "$output" == *"unchanged"* ]]
  [ ! -d "$BACKUP_DIR" ]
}

@test "install_file backs up differing destination" {
  printf 'old\n' > "$WORK/out"
  install_file "$SRC" "$WORK/out" 600
  [ "$(cat "$WORK/out")" = "one" ]
  [ "$(cat "$BACKUP_DIR${WORK}/out")" = "old" ]
}

@test "install_file refuses symlink destination" {
  ln -s "$WORK/real" "$WORK/link"
  run install_file "$SRC" "$WORK/link" 600
  [ "$status" -eq 1 ]
  [[ "$output" == *"symlink"* ]]
}

@test "install_file fails when destination parent is a file" {
  printf 'x' > "$WORK/blocker"
  run install_file "$SRC" "$WORK/blocker/out" 600
  [ "$status" -ne 0 ]
}

@test "install_file under DRY_RUN writes nothing" {
  DRY_RUN=true
  run install_file "$SRC" "$WORK/out" 600
  [ ! -e "$WORK/out" ]
  [[ "$output" == *"dry-run"* ]]
}

@test "backup is taken once per path" {
  printf 'a\n' > "$WORK/f"
  backup "$WORK/f"; printf 'b\n' > "$WORK/f"; backup "$WORK/f"
  [ "$(cat "$BACKUP_DIR${WORK}/f")" = "a" ]
}

@test "ensure_block appends block once" {
  ensure_block "$RC" 'export A=1'
  ensure_block "$RC" 'export A=1'
  [ "$(grep -c '>>> dotfiles >>>' "$RC")" = "1" ]
  [ "$(grep -c 'export A=1' "$RC")" = "1" ]
}

@test "ensure_block replaces changed content" {
  ensure_block "$RC" 'export A=1'
  ensure_block "$RC" 'export A=2'
  [ "$(grep -c 'export A=' "$RC")" = "1" ]
  grep -q 'export A=2' "$RC"
}

@test "ensure_block keeps user lines" {
  ensure_block "$RC" 'export A=1'
  grep -q 'autoload -U compinit' "$RC"
}

@test "ensure_block refuses symlink" {
  ln -s "$WORK/real" "$WORK/link"
  run ensure_block "$WORK/link" 'x'
  [ "$status" -eq 1 ]
}

@test "remove_legacy removes the three exact forms" {
  printf 'ZSH_ENV_PATH="${HOME}/.config/zsh_env"\nsource "${ZSH_ENV_PATH}/aliases"\nsource "${ZSH_ENV_PATH}/go"\nkeep me\n' > "$RC"
  remove_legacy "$RC"
  [ "$(cat "$RC")" = "keep me" ]
}

@test "remove_legacy strips literal backslash-n artifacts" {
  printf 'ZSH_ENV_PATH="/x"\\n\n\\n\nkeep\n' > "$RC"
  remove_legacy "$RC"
  [ "$(cat "$RC")" = "keep" ]
}

@test "remove_legacy keeps lookalike user lines" {
  printf 'source ~/my/aliases\nsource "$ZSH_ENV_PATH/aliases.backup"\nexport ZSH_ENV_PATH_EXTRA=1\n' > "$RC"
  remove_legacy "$RC"
  [ "$(wc -l < "$RC" | tr -d ' ')" = "3" ]
}

@test "remove_legacy does not touch lines inside markers" {
  printf '# >>> dotfiles >>>\nsource "${ZSH_ENV_PATH}/aliases"\n# <<< dotfiles <<<\nkeep\n' > "$RC"
  remove_legacy "$RC"
  [ "$(grep -c 'aliases' "$RC")" = "1" ]
  grep -q 'keep' "$RC"
}

@test "remove_legacy is a no-op when nothing matches" {
  printf 'export MINE=1\n' > "$RC"
  run remove_legacy "$RC"
  [[ "$output" == *"unchanged"* ]]
  [ ! -d "$BACKUP_DIR" ]
}
