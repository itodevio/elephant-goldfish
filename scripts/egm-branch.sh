#!/usr/bin/env bash
# egm-branch — feature-branch creation + foreign-feature collision detection.
#
# Contract (docs/designs/egm.md, Section 1 "Helper script contracts"):
#   egm-branch.sh ensure <feature>   -> prints branch name
#   egm-branch.sh check  <feature>   -> prints collision report (empty if clean)
#   egm-branch.sh base               -> prints merge-base(trunk, HEAD)
# Exit: 0 ok | 1 collision | 2 dirty tree or bad trunk | 64 usage
#
# `trunk` comes from .egm/config (default: main).
# `base` is ALWAYS merge-base(trunk, HEAD) — the single definition (D7).
#
# NOTE: this is a deterministic helper, not an enforcement mechanism (D5).

set -uo pipefail

die_usage() {
  echo "usage: egm-branch.sh {ensure|check|base} [<feature>]" >&2
  exit 64
}

repo_root() {
  git rev-parse --show-toplevel 2>/dev/null
}

read_trunk() {
  local cfg="$1/.egm/config" t=""
  if [ -f "$cfg" ]; then
    t=$(sed -n 's/^trunk:[[:space:]]*//p' "$cfg" | head -n1 | tr -d '[:space:]')
  fi
  printf '%s' "${t:-main}"
}

compute_base() {
  # $1 = trunk ref, $2 = repo root
  if ! git rev-parse --verify --quiet "$1" >/dev/null; then
    echo "egm-branch: trunk ref '$1' does not exist (set 'trunk:' in .egm/config)" >&2
    exit 2
  fi
  local b
  b=$(git merge-base "$1" HEAD 2>/dev/null)
  if [ -z "$b" ]; then
    echo "egm-branch: no merge-base between '$1' and HEAD" >&2
    exit 2
  fi
  printf '%s' "$b"
}

require_clean_tree() {
  if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
    echo "egm-branch: working tree is dirty — commit or stash before starting a feature" >&2
    exit 2
  fi
}

main() {
  local cmd="${1:-}"
  [ -n "$cmd" ] || die_usage

  local root
  root=$(repo_root) || { echo "egm-branch: not a git repository" >&2; exit 2; }
  [ -n "$root" ] || { echo "egm-branch: not a git repository" >&2; exit 2; }

  local trunk base
  trunk=$(read_trunk "$root")

  case "$cmd" in
    base)
      base=$(compute_base "$trunk" "$root") || exit $?
      printf '%s\n' "$base"
      ;;

    ensure)
      local feature="${2:-}"
      [ -n "$feature" ] || die_usage
      require_clean_tree
      base=$(compute_base "$trunk" "$root") || exit $?

      local branch="egm/${feature}"
      if git rev-parse --verify --quiet "refs/heads/${branch}" >/dev/null; then
        # Existing branch: its base must match, else the collision/diff math is wrong.
        local existing_base
        existing_base=$(git merge-base "$trunk" "$branch" 2>/dev/null)
        if [ "$existing_base" != "$base" ]; then
          echo "egm-branch: '${branch}' exists with a different base (${existing_base:-none} != ${base})" >&2
          exit 2
        fi
        git checkout --quiet "$branch" || exit 2
      else
        git checkout --quiet -b "$branch" "$base" || exit 2
      fi
      printf '%s\n' "$branch"
      ;;

    check)
      local feature="${2:-}"
      [ -n "$feature" ] || die_usage
      base=$(compute_base "$trunk" "$root") || exit $?

      # Foreign-trailer detector (D11): a commit in base..HEAD claiming a
      # DIFFERENT EGM-Feature. Untrailered commits are invisible to this — it is
      # a detector, not a guarantee of one-feature-per-branch.
      #
      # We scan the raw message for an EGM-Feature: line rather than using
      # %(trailers), because git only treats the LAST contiguous block as
      # trailers: a commit made with separate -m flags puts a blank line between
      # EGM-Feature and EGM-Step, which %(trailers) then ignores entirely. A
      # detector should be forgiving about placement.
      local foreign="" sha val
      while IFS= read -r sha; do
        [ -n "$sha" ] || continue
        val=$(git show -s --format='%B' "$sha" 2>/dev/null \
              | sed -n 's/^EGM-Feature:[[:space:]]*//p' | head -n1 | tr -d '[:space:]')
        if [ -n "$val" ] && [ "$val" != "$feature" ]; then
          foreign="${foreign}${sha:0:12} -> ${val}"$'\n'
        fi
      done < <(git log --format='%H' "${base}..HEAD" 2>/dev/null)
      foreign="${foreign%$'\n'}"

      if [ -n "$foreign" ]; then
        echo "egm-branch: branch carries commits for another EGM-Feature:" >&2
        printf '%s\n' "$foreign" >&2
        printf '%s\n' "$foreign"
        exit 1
      fi
      ;;

    *) die_usage ;;
  esac
}

main "$@"
