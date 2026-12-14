#!/usr/bin/env bats

setup() {
  source "$BATS_TEST_DIRNAME/../lib/common.sh"
  DRY_RUN=false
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
  run run_cmd touch "$BATS_TMPDIR/ran"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TMPDIR/ran" ]
}

@test "run under DRY_RUN does not execute" {
  DRY_RUN=true
  run run_cmd touch "$BATS_TMPDIR/not-ran"
  [ "$status" -eq 0 ]
  [ ! -f "$BATS_TMPDIR/not-ran" ]
  [[ "$output" == *"dry-run"* ]]
}
