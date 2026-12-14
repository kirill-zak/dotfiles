#!/usr/bin/env bats

setup() {
  set -e
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  REPO="$WORK/repo"; mkdir -p "$REPO/scripts" "$REPO/lib"
  export HOME="$WORK/home"; mkdir -p "$HOME"
  git -C "$REPO" init -q
  git -C "$REPO" config user.email t@t
  git -C "$REPO" config user.name t
  cp "$BATS_TEST_DIRNAME/../tools/install.sh" "$REPO/tools-install.sh"
  cp "$BATS_TEST_DIRNAME/../lib/common.sh" "$REPO/lib/common.sh"
  cp "$BATS_TEST_DIRNAME/../lib/verify.sh" "$REPO/lib/verify.sh"
  printf '#!/usr/bin/env bash\ntouch "$HOME/setup-ran"\n' > "$REPO/scripts/setup.sh"
  echo x > "$REPO/f"
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm init
  git -C "$REPO" tag -a v1 -m v1
}

teardown() { rm -rf "$WORK"; }

@test "install dies on unsigned tag" {
  run bash "$REPO/tools-install.sh" --ref v1
  [ "$status" -eq 1 ]
  [[ "$output" == *"signature"* ]]
  [ ! -e "$HOME/setup-ran" ]
}

@test "install proceeds with allow-unverified" {
  run bash "$REPO/tools-install.sh" --ref v1 --allow-unverified --no-chsh
  [ "$status" -eq 0 ]
  [ -e "$HOME/setup-ran" ]
}

@test "install dies outside a git clone" {
  mkdir -p "$WORK/plain"
  cp "$BATS_TEST_DIRNAME/../tools/install.sh" "$WORK/plain/"
  run bash "$WORK/plain/install.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"git clone"* ]]
}

@test "install refuses to update a dirty tree" {
  bash "$REPO/tools-install.sh" --ref v1 --allow-unverified --no-chsh >/dev/null
  echo dirty >> "$REPO/f"
  printf 'y' > "$REPO/f2"
  git -C "$REPO" add f2
  run bash "$REPO/tools-install.sh" --ref v1 --allow-unverified --no-chsh
  [ "$status" -eq 1 ]
  [[ "$output" == *"uncommitted"* ]]
}
