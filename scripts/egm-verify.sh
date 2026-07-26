#!/usr/bin/env bash
# egm-verify — run a .egm/config command, with confirm-before-first-exec.
#
# Contract (docs/designs/egm.md, Section 1 "Helper script contracts"):
#   egm-verify.sh run     <key>   -> echoes the command, then its output
#   egm-verify.sh confirm <key>   -> records the command hash as confirmed
# Exit: 0 pass | 1 command failed | 3 NEEDS CONFIRMATION | 4 key missing | 64 usage
#
# Why exit 3 (D7): a script invoked through the Bash tool has no human at stdin
# and cannot raise AskUserQuestion. So it REFUSES to run an unconfirmed command
# and exits 3 with the command on stdout; the Elephant then asks the human and,
# on approval, calls `confirm`. The confirmation is therefore a DISCIPLINE with a
# deterministic hand-off — not a structural gate.
#
# .egm/config is committed and executed, so it is untrusted input: confirmation
# SURFACES a command for a human to read; it does not neutralize hostile config.

set -uo pipefail

die_usage() {
  echo "usage: egm-verify.sh {run|confirm} <key>" >&2
  exit 64
}

repo_root() { git rev-parse --show-toplevel 2>/dev/null; }

# Read a single key's value from .egm/config (everything after the first ": ").
read_key() {
  local cfg="$1" key="$2"
  [ -f "$cfg" ] || return 1
  sed -n "s/^${key}:[[:space:]]*//p" "$cfg" | head -n1
}

cmd_hash() { printf '%s' "$1" | sha256sum | cut -d' ' -f1; }

# --- .egm/state.json helpers (normative schema in the design doc) -------------
state_get_confirmed() { # $1 state path, $2 hash -> prints "1" if confirmed
  local state="$1" hash="$2"
  [ -f "$state" ] || { printf '0'; return; }
  python3 - "$state" "$hash" <<'PY'
import json, sys
path, h = sys.argv[1], sys.argv[2]
try:
    with open(path) as f:
        data = json.load(f)
    if not isinstance(data, dict):
        raise ValueError("not an object")
except Exception as e:
    print("egm-verify: malformed %s (%s) — treating as empty" % (path, e), file=sys.stderr)
    data = {}
print("1" if data.get("confirmed", {}).get(h) else "0")
PY
}

state_set_confirmed() { # $1 state path, $2 hash
  local state="$1" hash="$2"
  mkdir -p "$(dirname "$state")"
  python3 - "$state" "$hash" <<'PY'
import json, os, sys
path, h = sys.argv[1], sys.argv[2]
data = {}
if os.path.exists(path):
    try:
        with open(path) as f:
            data = json.load(f)
        if not isinstance(data, dict):
            raise ValueError("not an object")
    except Exception as e:
        print("egm-verify: malformed %s (%s) — starting fresh" % (path, e), file=sys.stderr)
        data = {}
data.setdefault("confirmed", {})[h] = True
tmp = path + ".tmp"
with open(tmp, "w") as f:
    json.dump(data, f, indent=2, sort_keys=True)
    f.write("\n")
os.replace(tmp, path)
PY
}

main() {
  local action="${1:-}" key="${2:-}"
  [ -n "$action" ] && [ -n "$key" ] || die_usage

  local root
  root=$(repo_root)
  [ -n "$root" ] || { echo "egm-verify: not a git repository" >&2; exit 2; }

  local cfg="${root}/.egm/config" state="${root}/.egm/state.json" cmd hash

  cmd=$(read_key "$cfg" "$key")
  if [ -z "$cmd" ]; then
    echo "egm-verify: no '${key}' in .egm/config — verification INCOMPLETE for this step" >&2
    exit 4
  fi
  hash=$(cmd_hash "$cmd")

  case "$action" in
    confirm)
      state_set_confirmed "$state" "$hash"
      echo "egm-verify: confirmed ${key}: ${cmd}"
      ;;

    run)
      if [ "$(state_get_confirmed "$state" "$hash")" != "1" ]; then
        printf '%s\n' "$cmd"
        echo "egm-verify: '${key}' is not confirmed for this session." >&2
        echo "egm-verify: show the command above to the human; on approval run:" >&2
        echo "            egm-verify.sh confirm ${key}" >&2
        exit 3
      fi
      printf '$ %s\n' "$cmd"
      sh -c "$cmd"
      local rc=$?
      [ $rc -eq 0 ] || exit 1
      ;;

    *) die_usage ;;
  esac
}

main "$@"
