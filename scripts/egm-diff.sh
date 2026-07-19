#!/usr/bin/env bash
# egm-diff — produce a review diff (including newly-created files) and a
# worktree tree hash, WITHOUT mutating the real index.
#
# Contract (docs/designs/egm.md, Section 1 "Helper script contracts"):
#   egm-diff.sh write <out-path>   -> prints the path written
#   egm-diff.sh treehash           -> prints the worktree tree hash
# Exit: 0 ok | 1 git error | 64 usage
#
# Implementation note: the design originally said `git add -N` + reset. That
# mutates the real index and can collide with the subsequent commit (a review
# found this). We instead build a THROWAWAY index (GIT_INDEX_FILE) from HEAD +
# `add -A`, and diff/write-tree against that. Same observable contract — diff
# includes untracked files, index is untouched — with no cleanup to get wrong.
#
# The tree hash is what binds reviewed bytes to committed bytes (D8): `build`
# records it at review time and refuses to commit if it has changed.

set -uo pipefail

EMPTY_TREE=4b825dc642cb6eb9a060e54bf8d69288fbee4904

# Temp index path is global: an EXIT trap cannot see a function-local under `set -u`.
IDX=""
cleanup() { [ -n "${IDX:-}" ] && rm -f "$IDX"; }
trap cleanup EXIT

# NOTE: .egm/active, .egm/state.json and .egm/review/ MUST be git-ignored (done by
# /egm:init). Otherwise `add -A` below would fold the review artifacts into the
# tree hash, making it self-referential and unstable between calls.

die_usage() {
  echo "usage: egm-diff.sh {write <out-path>|treehash}" >&2
  exit 64
}

# Populate $1 as a temporary index reflecting HEAD + the entire worktree.
build_temp_index() {
  local idx="$1"
  if git rev-parse --verify --quiet HEAD >/dev/null; then
    GIT_INDEX_FILE="$idx" git read-tree HEAD || return 1
  else
    GIT_INDEX_FILE="$idx" git read-tree --empty || return 1
  fi
  # -A picks up new + modified + deleted, honouring .gitignore.
  GIT_INDEX_FILE="$idx" git add -A -- . || return 1
}

base_tree() {
  if git rev-parse --verify --quiet HEAD >/dev/null; then printf 'HEAD'; else printf '%s' "$EMPTY_TREE"; fi
}

main() {
  local cmd="${1:-}"
  [ -n "$cmd" ] || die_usage

  local root
  root=$(git rev-parse --show-toplevel 2>/dev/null)
  [ -n "$root" ] || { echo "egm-diff: not a git repository" >&2; exit 1; }
  cd "$root" || exit 1

  local rc=0
  IDX=$(mktemp "${TMPDIR:-/tmp}/egm-index.XXXXXX") || exit 1
  # git wants to create the index itself; start from a non-existent path.
  rm -f "$IDX"

  build_temp_index "$IDX" || { echo "egm-diff: failed to build temporary index" >&2; exit 1; }
  local idx="$IDX"

  case "$cmd" in
    write)
      local out="${2:-}"
      [ -n "$out" ] || die_usage
      mkdir -p "$(dirname "$out")" || exit 1
      GIT_INDEX_FILE="$idx" git diff --cached --binary "$(base_tree)" > "$out"
      rc=$?
      [ $rc -eq 0 ] || { echo "egm-diff: git diff failed" >&2; exit 1; }
      printf '%s\n' "$out"
      ;;

    treehash)
      GIT_INDEX_FILE="$idx" git write-tree
      rc=$?
      [ $rc -eq 0 ] || { echo "egm-diff: git write-tree failed" >&2; exit 1; }
      ;;

    *) die_usage ;;
  esac
}

main "$@"
