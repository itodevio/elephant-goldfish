#!/usr/bin/env bash
# egm-cap — persisted revision-cap counters in .egm/state.json.
#
# Contract (docs/designs/egm.md, Section 1 "Helper script contracts"):
#   egm-cap.sh get   <name>           -> prints current count
#   egm-cap.sh inc   <name> <limit>   -> increments, prints new count
#   egm-cap.sh reset <name>           -> sets 0, prints 0
# Exit: 0 ok | 1 at/over limit (after inc) | 64 usage
#
# The <limit> is CALLER-SUPPLIED and explicit in the CLI (design: 3 for the
# `design` revise loop, 5 for code-review loops) so the policy lives in the
# command that owns the loop, not hidden in this script.
#
# Counter names (normative): "design:<feature>", "build:<feature>:<k>",
# "fix:<invocation>". `fix` counters are per-invocation by design (D10).
#
# NOTE: deterministic helper, not enforcement (D5) — a model that never calls
# this simply has no cap. Also, .egm/state.json is git-ignored, so a fresh clone
# resets counts; the durable escalation signal is `escalated: true` in the
# committed design doc.

set -uo pipefail

die_usage() {
  echo "usage: egm-cap.sh {get <name>|inc <name> <limit>|reset <name>}" >&2
  exit 64
}

state_op() { # $1 state path, $2 op, $3 name, $4 limit(optional)
  python3 - "$1" "$2" "$3" "${4:-0}" <<'PY'
import json, os, sys

path, op, name, limit = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4] or 0)

data = {}
if os.path.exists(path):
    try:
        with open(path) as f:
            data = json.load(f)
        if not isinstance(data, dict):
            raise ValueError("not an object")
    except Exception as e:
        print("egm-cap: malformed %s (%s) — treating as empty" % (path, e), file=sys.stderr)
        data = {}

caps = data.setdefault("caps", {})
if not isinstance(caps, dict):
    print("egm-cap: 'caps' is not an object — resetting it", file=sys.stderr)
    caps = data["caps"] = {}

cur = caps.get(name, 0)
if not isinstance(cur, int):
    cur = 0

if op == "get":
    print(cur)
    sys.exit(0)

if op == "inc":
    cur += 1
elif op == "reset":
    cur = 0
else:
    print("egm-cap: unknown op %s" % op, file=sys.stderr)
    sys.exit(64)

caps[name] = cur
os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
tmp = path + ".tmp"
with open(tmp, "w") as f:
    json.dump(data, f, indent=2, sort_keys=True)
    f.write("\n")
os.replace(tmp, path)

print(cur)
# exit 1 once the cap is reached/exceeded, so the caller can hard-stop + escalate
sys.exit(1 if (op == "inc" and limit > 0 and cur >= limit) else 0)
PY
}

main() {
  local op="${1:-}" name="${2:-}" limit="${3:-}"
  [ -n "$op" ] && [ -n "$name" ] || die_usage
  [ "$op" = "inc" ] && [ -z "$limit" ] && die_usage

  local root
  root=$(git rev-parse --show-toplevel 2>/dev/null)
  [ -n "$root" ] || { echo "egm-cap: not a git repository" >&2; exit 1; }

  state_op "${root}/.egm/state.json" "$op" "$name" "$limit"
}

main "$@"
