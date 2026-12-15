#!/usr/bin/env bash
#
# Bootstrap and update the dotfiles checkout.
#
# Trust model: DOTFILES_SIGNING_FPR below is the root of trust. An update runs
# this script from the already-trusted clone, so a compromised repository
# cannot swap both the tag and the fingerprint without failing the check.

set -euo pipefail

DOTFILES_REF="v1.0.0"
DOTFILES_SIGNING_FPR="SHA256:7HIK457c6WcbYG9GTOmdfUinEFDMzWPGUKmRfdjOSjo"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if ! command -v git >/dev/null 2>&1; then
  printf 'error: git is required\n' >&2
  exit 1
fi

if ! REPO_ROOT="$(git -C "$SCRIPT_DIR" rev-parse --show-toplevel 2>/dev/null)"; then
  printf 'error: not inside a dotfiles clone. Run:\n' >&2
  printf '  git clone --branch %s --depth 1 git@github.com:kirill-zak/dotfiles.git\n' "$DOTFILES_REF" >&2
  printf '  bash <clone>/tools/install.sh\n' >&2
  exit 1
fi

# Refuse a dirty tree before sourcing anything from it: the check must cover
# the code that is about to run.
if [ -n "$(git -C "$REPO_ROOT" status --porcelain)" ]; then
  printf 'error: uncommitted changes in %s; commit or stash them before updating\n' "$REPO_ROOT" >&2
  exit 1
fi

# shellcheck source=../lib/common.sh
source "${REPO_ROOT}/lib/common.sh"
# shellcheck source=../lib/verify.sh
source "${REPO_ROOT}/lib/verify.sh"

REF="$DOTFILES_REF"
DRY_RUN=false
ASSUME_YES=false
ALLOW_UNVERIFIED=false
REMOVE_LEGACY_CLONE=false
SETUP_ARGS=()

while [ $# -gt 0 ]; do
  case "$1" in
    --ref)
      shift
      [ $# -gt 0 ] || die "--ref needs a value"
      REF="$1"
      ;;
    --allow-unverified) ALLOW_UNVERIFIED=true ;;
    --dry-run) DRY_RUN=true; SETUP_ARGS+=(--dry-run) ;;
    --yes) ASSUME_YES=true; SETUP_ARGS+=(--yes) ;;
    --skip-brew) SETUP_ARGS+=(--skip-brew) ;;
    --no-chsh) SETUP_ARGS+=(--no-chsh) ;;
    --remove-legacy-clone) REMOVE_LEGACY_CLONE=true ;;
    *) die "unknown flag: $1" ;;
  esac
  shift
done

# run_cmd reads DRY_RUN from this shell; export it so sourced helpers agree.
export DRY_RUN

# Fetching updates refs only; the working tree is untouched until checkout.
# A local clone without a remote has nothing to fetch; skip rather than fail.
if git -C "$REPO_ROOT" remote get-url origin >/dev/null 2>&1; then
  git -C "$REPO_ROOT" fetch --tags --prune --quiet || die "git fetch failed"
fi

ALLOWED_SIGNERS="${REPO_ROOT}/config/ssh/allowed_signers"

if [ "$ALLOW_UNVERIFIED" != true ]; then
  verify_tag_signature "$REPO_ROOT" "$REF" "$DOTFILES_SIGNING_FPR" "$ALLOWED_SIGNERS" \
    || die "tag signature check failed: $REF"
  log "verified tag $REF signed by $DOTFILES_SIGNING_FPR"
else
  warn "signature verification disabled by --allow-unverified"
fi

if [ "$DRY_RUN" = true ]; then
  log "[dry-run] would checkout $REF"
else
  git -C "$REPO_ROOT" checkout --detach --quiet "$REF" || die "cannot checkout $REF"
fi

LEGACY_CLONE="${HOME}/Projects/github.com/kirill-zak/dotfiles"
if [ -d "$LEGACY_CLONE" ]; then
  # -ef follows symlinks: a symlink alias of this checkout is still this
  # checkout, and deleting it would delete the code that is running.
  if [ "$LEGACY_CLONE" -ef "$REPO_ROOT" ]; then
    die "legacy clone path is this checkout: $LEGACY_CLONE"
  fi
  case "$REPO_ROOT" in
    "$LEGACY_CLONE"/*) die "this checkout is inside the legacy clone: $REPO_ROOT" ;;
  esac
  warn "legacy clone found: $LEGACY_CLONE"
  if [ "$REMOVE_LEGACY_CLONE" = true ]; then
    if [ "$DRY_RUN" = true ]; then
      log "[dry-run] would remove $LEGACY_CLONE"
    else
      if [ "$ASSUME_YES" != true ]; then
        printf 'Remove %s? [y/N] ' "$LEGACY_CLONE"
        read -r answer || answer=""
        case "$answer" in
          [yY]*) ;;
          *) die "aborted: legacy clone not removed" ;;
        esac
      fi
      run_cmd rm -rf "$LEGACY_CLONE"
    fi
  fi
fi

if [ "${#SETUP_ARGS[@]}" -gt 0 ]; then
  bash "${REPO_ROOT}/scripts/setup.sh" "${SETUP_ARGS[@]}"
else
  bash "${REPO_ROOT}/scripts/setup.sh"
fi
