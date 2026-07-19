#!/usr/bin/env bash
# no_code_guard — the No-Code rule. THE one structural mechanism in EGM (D3).
#
# PreToolUse hook on Edit|Write|MultiEdit|NotebookEdit. It fires without the
# model's cooperation, so unlike the scripts/ helpers it holds whether or not the
# model wants it to.
#
# Decision order (flat and stateless by design — D6):
#   1. DENY ALWAYS, marker or not: .egm/active and .egm/state.json. These are the
#      guard's own control files; if they were writable the model could disarm the
#      guard and reset every cap with a single Write.
#   2. ALLOW if no .egm/active marker, or its branch != the current branch.
#   3. ALLOW writes under docs/ or .egm/review/, or any file named README.md —
#      writing the design doc IS the work of the design phase.
#   4. BLOCK everything else: exit 2 with a reason on stderr.
#
# Honest scope: this matches file-write TOOLS only. It does not match Bash, so a
# model with shell can still write source or `rm .egm/active`. It stops accidental
# writes during design; it is not a sandbox (D3).
#
# Exit: 0 allow | 2 block (reason on stderr).

set -uo pipefail

payload=$(cat)

# --- extract tool name + target path (NotebookEdit uses notebook_path) --------
info=$(printf '%s' "$payload" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
    if not isinstance(d, dict):
        d = {}
except Exception:
    d = {}
ti = d.get("tool_input") or {}
if not isinstance(ti, dict):
    ti = {}
print(d.get("tool_name", "") or "")
print(ti.get("file_path") or ti.get("notebook_path") or "")
' 2>/dev/null)

tool=$(printf '%s' "$info" | sed -n 1p)
target=$(printf '%s' "$info" | sed -n 2p)

# Nothing to judge -> allow (never block on a payload we failed to parse).
[ -n "$target" ] || exit 0

root=$(git rev-parse --show-toplevel 2>/dev/null)
[ -n "$root" ] || exit 0   # not a git repo: EGM isn't managing this tree

# --- normalise the target to a repo-relative path -----------------------------
rel=$(python3 -c '
import os, sys
target, root = sys.argv[1], sys.argv[2]
if not os.path.isabs(target):
    target = os.path.join(os.getcwd(), target)
print(os.path.relpath(os.path.realpath(target), os.path.realpath(root)))
' "$target" "$root" 2>/dev/null)

[ -n "$rel" ] || exit 0
case "$rel" in ../*) exit 0 ;; esac   # outside the repo: not our business

block() {
  echo "EGM No-Code guard: blocked ${tool} -> ${rel}" >&2
  echo "$1" >&2
  exit 2
}

# --- 1. the guard's own control files are never writable by a tool ------------
case "$rel" in
  .egm/active|.egm/state.json)
    block "This is the No-Code guard's own state. It is never writable via file-write tools, so a design session cannot silently disarm itself or reset its caps. To end a design: /egm:design <feature> then choose cancel (or remove .egm/active by hand)."
    ;;
esac

# --- 2. is a design session armed for THIS branch? ----------------------------
marker="${root}/.egm/active"
[ -f "$marker" ] || exit 0

marker_branch=$(python3 -c '
import json, sys
try:
    with open(sys.argv[1]) as f:
        print((json.load(f) or {}).get("branch", "") or "")
except Exception:
    print("")
' "$marker" 2>/dev/null)

current_branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)

# Flat rule (D6): block only when the marker's branch matches the current branch.
# An unresolvable branch (detached HEAD) therefore does NOT match and is allowed —
# deliberately simple: the previous TTL/heartbeat/fail-closed machine had more
# exploitable seams than it closed, guarding a deterrent shell bypasses anyway.
[ -n "$marker_branch" ] || exit 0
[ "$marker_branch" = "$current_branch" ] || exit 0

marker_feature=$(python3 -c '
import json, sys
try:
    with open(sys.argv[1]) as f:
        print((json.load(f) or {}).get("feature", "") or "")
except Exception:
    print("")
' "$marker" 2>/dev/null)

# --- 3. paths that ARE the design phase's work --------------------------------
base=$(basename -- "$rel")
case "$rel" in
  docs/*|.egm/review/*) exit 0 ;;
esac
[ "$base" = "README.md" ] && exit 0

# --- 4. everything else is source: block --------------------------------------
block "A design session for '${marker_feature:-?}' is active on branch '${current_branch}'. Design first, code second — finish or cancel /egm:design before editing source. Allowed meanwhile: docs/, .egm/review/, and README.md files."
