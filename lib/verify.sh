#!/usr/bin/env bash
#
# Tag signature verification. Sourced, never executed.

# verify_tag_signature(repo, ref, expected_fpr)
#
# Returns 0 only when ref is an annotated tag in repo whose signature was made
# by the key carrying expected_fpr. Everything else — missing tag, unsigned
# tag, a valid signature from a different key, a verifier that prints nothing —
# returns 1. Callers must treat 1 as "do not run".
verify_tag_signature() {
  local repo="$1" ref="$2" fpr="$3" out
  if [ -z "$repo" ] || [ -z "$ref" ] || [ -z "$fpr" ]; then
    return 1
  fi
  git -C "$repo" rev-parse -q --verify "refs/tags/${ref}" >/dev/null 2>&1 || return 1
  out="$(git -C "$repo" verify-tag --raw "$ref" 2>&1)" || return 1
  printf '%s\n' "$out" | grep -Fq -- "$fpr" || return 1
  return 0
}
