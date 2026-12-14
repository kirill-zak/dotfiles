#!/usr/bin/env bats

setup() {
  set -e
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  source "$BATS_TEST_DIRNAME/../lib/verify.sh"
  REPO="$WORK/repo"; mkdir -p "$REPO"
  git -C "$REPO" init -q
  git -C "$REPO" config user.email t@t
  git -C "$REPO" config user.name t
  git -C "$REPO" config commit.gpgsign false
  git -C "$REPO" config tag.gpgsign false
  echo x > "$REPO/f"
  git -C "$REPO" add f
  git -C "$REPO" commit -qm init
  KEY="$WORK/key"
  ssh-keygen -q -t ed25519 -N '' -f "$KEY"
  FPR="$(ssh-keygen -lf "$KEY.pub" | awk '{print $2}')"
  printf 'test %s\n' "$(cat "$KEY.pub")" > "$WORK/allowed_signers"
  git -C "$REPO" config gpg.ssh.allowedSignersFile "$WORK/allowed_signers"
}

teardown() { rm -rf "$WORK"; }

@test "verify rejects unsigned tag" {
  git -C "$REPO" tag -a v1 -m v1
  run verify_tag_signature "$REPO" v1 "$FPR"
  [ "$status" -ne 0 ]
}

@test "verify accepts tag signed by expected key" {
  git -C "$REPO" config gpg.format ssh
  git -C "$REPO" config user.signingkey "$KEY"
  git -C "$REPO" tag -s v2 -m v2
  run verify_tag_signature "$REPO" v2 "$FPR"
  [ "$status" -eq 0 ]
}

@test "verify rejects tag signed by another key" {
  git -C "$REPO" config gpg.format ssh
  git -C "$REPO" config user.signingkey "$KEY"
  git -C "$REPO" tag -s v3 -m v3
  run verify_tag_signature "$REPO" v3 "SHA256:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
  [ "$status" -ne 0 ]
}

@test "verify rejects missing tag" {
  run verify_tag_signature "$REPO" v999 "$FPR"
  [ "$status" -ne 0 ]
}

@test "verify ignores a fingerprint used as the principal" {
  OTHER="$WORK/other"
  ssh-keygen -q -t ed25519 -N '' -f "$OTHER"
  printf '%s %s\n' "$FPR" "$(cat "$OTHER.pub")" > "$WORK/allowed_signers"
  git -C "$REPO" config gpg.format ssh
  git -C "$REPO" config user.signingkey "$OTHER"
  git -C "$REPO" tag -s v4 -m v4
  run verify_tag_signature "$REPO" v4 "$FPR"
  [ "$status" -ne 0 ]
}
