#!/usr/bin/env bats

setup() {
  set -e
  WORK="$(mktemp -d "$BATS_TMPDIR/work.XXXXXX")"
  REPO="$WORK/repo"; mkdir -p "$REPO/scripts" "$REPO/lib" "$REPO/config/ssh"
  export HOME="$WORK/home"; mkdir -p "$HOME"
  git -C "$REPO" init -q
  git -C "$REPO" config user.email t@t
  git -C "$REPO" config user.name t
  # Hermetic: a global signing config must not change what these tests create.
  git -C "$REPO" config commit.gpgsign false
  git -C "$REPO" config tag.gpgsign false
  KEY="$WORK/key"
  ssh-keygen -q -t ed25519 -N '' -f "$KEY"
  FPR="$(ssh-keygen -lf "$KEY.pub" | awk '{print $2}')"
  printf 'test %s\n' "$(cat "$KEY.pub")" > "$REPO/config/ssh/allowed_signers"
  git -C "$REPO" config gpg.format ssh
  git -C "$REPO" config user.signingkey "$KEY"
  cp "$BATS_TEST_DIRNAME/../tools/install.sh" "$REPO/tools-install.sh"
  sed "s|^DOTFILES_SIGNING_FPR=.*|DOTFILES_SIGNING_FPR=\"$FPR\"|" \
    "$REPO/tools-install.sh" > "$REPO/tools-install.tmp"
  mv "$REPO/tools-install.tmp" "$REPO/tools-install.sh"
  cp "$BATS_TEST_DIRNAME/../lib/common.sh" "$REPO/lib/common.sh"
  cp "$BATS_TEST_DIRNAME/../lib/verify.sh" "$REPO/lib/verify.sh"
  printf '#!/usr/bin/env bash\ntouch "$HOME/setup-ran"\n' > "$REPO/scripts/setup.sh"
  echo x > "$REPO/f"
  git -C "$REPO" add -A
  git -C "$REPO" commit -qm init
  git -C "$REPO" tag -a v1 -m v1
  git -C "$REPO" tag -s v2 -m v2
}

teardown() { rm -rf "$WORK"; }

@test "install dies on unsigned tag" {
  run bash "$REPO/tools-install.sh" --ref v1
  [ "$status" -eq 1 ]
  [[ "$output" == *"signature"* ]]
  [ ! -e "$HOME/setup-ran" ]
}

@test "install proceeds with a valid signed tag" {
  run bash "$REPO/tools-install.sh" --ref v2 --no-chsh
  [ "$status" -eq 0 ]
  [[ "$output" == *"verified tag v2"* ]]
  [ -e "$HOME/setup-ran" ]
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

@test "install dry-run does not move HEAD" {
  before="$(git -C "$REPO" rev-parse HEAD)"
  run bash "$REPO/tools-install.sh" --ref v1 --allow-unverified --dry-run --no-chsh
  [ "$status" -eq 0 ]
  [ "$(git -C "$REPO" rev-parse HEAD)" = "$before" ]
}

@test "install removes a legacy clone when asked" {
  LEGACY="$HOME/Projects/github.com/kirill-zak/dotfiles"
  mkdir -p "$LEGACY"; echo old > "$LEGACY/f"
  run bash "$REPO/tools-install.sh" --ref v1 --allow-unverified --no-chsh \
    --remove-legacy-clone --yes
  [ "$status" -eq 0 ]
  [ ! -e "$LEGACY" ]
}

@test "install refuses to delete the checkout it runs from" {
  LEGACY="$HOME/Projects/github.com/kirill-zak/dotfiles"
  mkdir -p "$(dirname "$LEGACY")"
  ln -s "$REPO" "$LEGACY"
  run bash "$REPO/tools-install.sh" --ref v1 --allow-unverified --no-chsh \
    --remove-legacy-clone --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"this checkout"* ]]
  [ -f "$REPO/f" ]
}
