#!/usr/bin/env bash
#
# Tag signature verification. Sourced, never executed.

# verify_tag_signature(repo, ref, expected_fpr[, allowed_signers])
#
# Returns 0 only when ref is an annotated tag in repo whose signature was made
# by the key carrying expected_fpr. Everything else — missing tag, unsigned
# tag, a valid signature from a different key, a verifier that prints nothing —
# returns 1. Callers must treat 1 as "do not run".
#
# When allowed_signers is given, it is passed to git explicitly, so the check
# does not depend on the user's global config.
verify_tag_signature() {
  local repo="$1" ref="$2" fpr="$3" allowed="${4:-}" out
  if [ -z "$repo" ] || [ -z "$ref" ] || [ -z "$fpr" ]; then
    return 1
  fi
  git -C "$repo" rev-parse -q --verify "refs/tags/${ref}" >/dev/null 2>&1 || return 1
  if [ -n "$allowed" ]; then
    out="$(git -C "$repo" -c "gpg.ssh.allowedSignersFile=$allowed" \
      verify-tag --raw "$ref" 2>&1)" || return 1
  else
    out="$(git -C "$repo" verify-tag --raw "$ref" 2>&1)" || return 1
  fi
  # Match the fingerprint only where git prints the signing key. A principal
  # that merely looks like a fingerprint must not satisfy the check.
  if printf '%s\n' "$out" | awk -v f="$fpr" '
      $1 == "[GNUPG:]" && $2 == "VALIDSIG" && $3 == f { found = 1 }
      END { exit found ? 0 : 1 }
    '; then
    return 0
  fi
  printf '%s\n' "$out" \
    | sed -n 's/.* with [A-Za-z0-9]* key \([^ ]*\)$/\1/p' \
    | grep -Fxq -- "$fpr"
}
