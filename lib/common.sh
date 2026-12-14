#!/usr/bin/env bash
#
# Shared helpers for the dotfiles installer.
#
# This file is sourced, never executed: `set -euo pipefail` belongs to each
# entrypoint so that library code stays testable in isolation.

BLOCK_START='# >>> dotfiles >>>'
BLOCK_END='# <<< dotfiles <<<'

# Mode of a path as an octal string, portable across BSD and GNU stat.
# GNU is probed first: `stat -f` on GNU means "filesystem" and prints a block
# dump to stdout, which would corrupt the result.
_mode_of() {
  local out
  out="$(stat -c '%a' "$1" 2>/dev/null)" || out=""
  if [ -z "$out" ]; then
    out="$(stat -f '%Lp' "$1" 2>/dev/null)" || out=""
  fi
  case "$out" in
    ''|*[!0-7]*) return 1 ;;
  esac
  printf '%s\n' "$out"
}

# Absolute path with every `..` and symlinked directory resolved. The final
# component is not resolved, so callers can still detect a symlink target.
_physical_path() {
  local p="$1" dir base
  if [ -d "$p" ]; then
    (cd -P "$p" && pwd -P)
    return
  fi
  dir="$(cd -P "$(dirname "$p")" 2>/dev/null && pwd -P)" || return 1
  base="$(basename "$p")"
  case "$dir" in
    /) printf '/%s\n' "$base" ;;
    *) printf '%s/%s\n' "$dir" "$base" ;;
  esac
}

# Lexically remove `.` and `..` components. Symlinks are not resolved, so the
# caller's absolute prefix is preserved; the result can never climb upwards.
_clean_path() {
  local p="$1"
  case "$p" in
    /*) ;;
    *) p="${PWD}/${p}" ;;
  esac
  awk -v p="$p" 'BEGIN {
    n = split(p, part, "/")
    out = ""
    for (i = 1; i <= n; i++) {
      if (part[i] == "" || part[i] == ".") continue
      if (part[i] == "..") { sub(/\/[^\/]*$/, "", out); continue }
      out = out "/" part[i]
    }
    if (out == "") out = "/"
    print out
  }'
}

# A marker block must be balanced; a lone start marker would make the next
# rewrite drop everything after it.
_block_check() {
  local file="$1" starts ends
  [ -f "$file" ] || return 0
  starts="$(grep -Fxc "$BLOCK_START" "$file" || true)"
  ends="$(grep -Fxc "$BLOCK_END" "$file" || true)"
  if [ "$starts" != "$ends" ]; then
    die "unterminated dotfiles block in $file"
  fi
}

log() {
  printf '%s\n' "$*"
}

warn() {
  printf 'warn: %s\n' "$*" >&2
}

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "command not found: $1"
}

run_cmd() {
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] $*"
    return 0
  fi
  log "+ $*"
  "$@"
}

# Copy a path into $BACKUP_DIR, mirroring its absolute location, at most once
# per run. A failed backup is fatal: overwriting without a copy is worse.
backup() {
  local path="$1" dest clean
  case " ${BACKED_UP:-} " in
    *" $path "*) return 0 ;;
  esac
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] backup $path"
    BACKED_UP="${BACKED_UP:-} $path"
    return 0
  fi
  # Mirror the cleaned location: a path containing `..` must not be able to
  # climb out of $BACKUP_DIR.
  clean="$(_clean_path "$path")" || die "cannot clean path: $path"
  dest="$BACKUP_DIR/${clean#/}"
  mkdir -p "$(dirname "$dest")" || die "cannot create backup directory: $(dirname "$dest")"
  cp -pR "$path" "$dest" || die "cannot back up: $path"
  BACKED_UP="${BACKED_UP:-} $path"
  log "backed up: $path -> $dest"
}

# Install src at dst with mode. Writes through a temp file in the same
# directory and renames it, so dst is never observed half-written.
install_file() {
  local src="$1" dst="$2" mode="$3" tmp dir
  dir="$(dirname "$dst")"
  if [ -L "$dst" ]; then
    die "refusing to write through symlink: $dst"
  fi
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    if [ "$(_mode_of "$dst")" = "$mode" ]; then
      log "unchanged: $dst"
      return 0
    fi
    if [ "${DRY_RUN:-false}" = "true" ]; then
      log "[dry-run] chmod $mode $dst"
      return 0
    fi
    chmod "$mode" "$dst" || die "cannot chmod $dst"
    log "installed: $dst"
    return 0
  fi
  if [ "${DRY_RUN:-false}" = "true" ]; then
    log "[dry-run] install $dst"
    return 0
  fi
  if [ -e "$dst" ]; then
    backup "$dst"
  fi
  mkdir -p "$dir" || die "cannot create directory: $dir"
  tmp="$(mktemp "$dir/.dotfiles.XXXXXX")" || die "cannot create temp file in $dir"
  cp "$src" "$tmp" || die "cannot copy $src"
  chmod "$mode" "$tmp" || die "cannot chmod $tmp"
  mv "$tmp" "$dst" || die "cannot move $tmp to $dst"
  log "installed: $dst"
}

# Write file without its managed block, then append the block.
_block_render() {
  local file="$1" out="$2" content="$3"
  if [ -f "$file" ]; then
    awk -v s="$BLOCK_START" -v e="$BLOCK_END" '
      $0 == s { inb = 1; next }
      $0 == e { inb = 0; next }
      !inb { print }
    ' "$file" > "$out" || die "cannot rewrite $file"
  else
    : > "$out" || die "cannot create $out"
  fi
  printf '\n%s\n%s\n%s\n' "$BLOCK_START" "$content" "$BLOCK_END" >> "$out" \
    || die "cannot write $out"
}

# Replace or append the managed block in file. Idempotent: an identical block
# is left untouched and produces no backup.
ensure_block() {
  local file="$1" content="$2" tmp dir current
  dir="$(dirname "$file")"
  if [ -L "$file" ]; then
    die "refusing to write through symlink: $file"
  fi
  _block_check "$file"
  if [ -f "$file" ]; then
    current="$(awk -v s="$BLOCK_START" -v e="$BLOCK_END" '
      $0 == s { inb = 1; next }
      $0 == e { inb = 0; next }
      inb { print }
    ' "$file")"
    if [ "$current" = "$content" ]; then
      log "unchanged: $file"
      return 0
    fi
  fi
  if [ "${DRY_RUN:-false}" = "true" ]; then
    tmp="$(mktemp "$dir/.dotfiles.XXXXXX")" || die "cannot create temp file in $dir"
    _block_render "$file" "$tmp" "$content"
    if [ -f "$file" ]; then
      diff -u "$file" "$tmp" || true
    else
      cat "$tmp"
    fi
    rm -f "$tmp"
    log "[dry-run] update block in $file"
    return 0
  fi
  if [ -f "$file" ]; then
    backup "$file"
  else
    mkdir -p "$dir" || die "cannot create directory: $dir"
    : > "$file" || die "cannot create file: $file"
  fi
  tmp="$(mktemp "$dir/.dotfiles.XXXXXX")" || die "cannot create temp file in $dir"
  _block_render "$file" "$tmp" "$content"
  chmod "$(_mode_of "$file")" "$tmp" || die "cannot chmod $tmp"
  mv "$tmp" "$file" || die "cannot move $tmp to $file"
  log "updated block in $file"
}

# Remove only the legacy lines this repo used to append to ~/.zshrc: the
# ZSH_ENV_PATH assignment, the two source lines, and literal "\n" artifacts.
# Lookalike user lines are kept. A no-op run takes no backup and rewrites
# nothing, so setup stays idempotent.
remove_legacy() {
  local file="$1" tmp cnt removed look
  if [ -L "$file" ]; then
    die "refusing to write through symlink: $file"
  fi
  if [ ! -f "$file" ]; then
    log "unchanged: $file"
    return 0
  fi
  _block_check "$file"
  cnt="$(mktemp)" || die "cannot create temp file"
  tmp="$(mktemp "$(dirname "$file")/.dotfiles.XXXXXX")" || die "cannot create temp file"
  awk -v s="$BLOCK_START" -v e="$BLOCK_END" -v cnt="$cnt" '
    $0 == s { inb = 1; print; next }
    $0 == e { inb = 0; print; next }
    inb { print; next }
    {
      line = $0
      if (line == "\\n") { removed++; next }
      cand = line
      if (cand ~ /\\n$/) { sub(/\\n$/, "", cand) }
      if (cand ~ /^[[:space:]]*ZSH_ENV_PATH=/) { removed++; next }
      if (cand ~ /^[[:space:]]*source[[:space:]]+"?\$\{?ZSH_ENV_PATH\}?\/(aliases|go)"?[[:space:]]*$/) { removed++; next }
      if (line ~ /ZSH_ENV_PATH/) { look++ }
      print line
    }
    END { printf "%d %d\n", removed, look > cnt }
  ' "$file" > "$tmp" || die "cannot rewrite $file"
  read -r removed look < "$cnt" || removed=0
  rm -f "$cnt"
  if [ "${removed:-0}" -eq 0 ]; then
    rm -f "$tmp"
    log "unchanged: $file"
    return 0
  fi
  if [ "${DRY_RUN:-false}" = "true" ]; then
    rm -f "$tmp"
    log "[dry-run] remove $removed legacy line(s) from $file"
    return 0
  fi
  backup "$file"
  chmod "$(_mode_of "$file")" "$tmp" || die "cannot chmod $tmp"
  mv "$tmp" "$file" || die "cannot move $tmp to $file"
  log "removed $removed legacy line(s) from $file"
  if [ "${look:-0}" -gt 0 ]; then
    warn "left $look lookalike line(s) in $file"
  fi
}
