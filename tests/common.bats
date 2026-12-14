#!/usr/bin/env bats

teardown() { rm -rf "$WORK"; }

setup() {
  source "$BATS_TEST_DIRNAME/../lib/common.sh"
  DRY_RUN=false; BACKED_UP=""
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  BACKUP_DIR="$WORK/backups"
  SRC="$BATS_TEST_DIRNAME/fixtures/src"; mkdir -p "$(dirname "$SRC")"
  printf 'one\n' > "$SRC"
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
