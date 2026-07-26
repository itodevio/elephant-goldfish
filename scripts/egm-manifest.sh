#!/usr/bin/env bash
# egm-manifest — extract a design doc's declared file manifest and status.
#
# The Files: convention is fixed by core/document-schema.md (D19): each Section-3
# step carries a `Files:` entry, and every file is a backticked `path` token. The
# entry may wrap over several lines; it ends at a blank line, a *Verify:* line, or
# the next heading.
#
# Contract:
#   egm-manifest.sh paths  <doc>   -> declared paths, one per line, de-duplicated
#   egm-manifest.sh status <doc>   -> the frontmatter status value
#   egm-manifest.sh feature <doc>  -> the frontmatter feature value
# Exit: 0 ok | 1 unreadable doc | 64 usage
#
# Parsing lives here rather than in the drift prompt so it is deterministic and
# testable, instead of a model eyeballing markdown (D5).

set -uo pipefail

die_usage() { echo "usage: egm-manifest.sh {paths|status|feature} <doc>" >&2; exit 64; }

main() {
  local op="${1:-}" doc="${2:-}"
  [ -n "$op" ] && [ -n "$doc" ] || die_usage
  [ -r "$doc" ] || { echo "egm-manifest: cannot read $doc" >&2; exit 1; }

  case "$op" in
    status|feature)
      python3 - "$doc" "$op" <<'PY'
import re, sys
doc, key = sys.argv[1], sys.argv[2]
text = open(doc, encoding="utf-8").read()
m = re.match(r"^---\n(.*?)\n---", text, re.S)
if not m:
    sys.exit(0)
for line in m.group(1).splitlines():
    if line.startswith(key + ":"):
        print(line.split(":", 1)[1].strip())
        break
PY
      ;;

    paths)
      python3 - "$doc" <<'PY'
import re, sys

doc = sys.argv[1]
lines = open(doc, encoding="utf-8").read().splitlines()

blocks, buf, collecting = [], [], False
for ln in lines:
    if ln.startswith("Files:"):
        if buf:
            blocks.append(" ".join(buf))
        buf, collecting = [ln], True
        continue
    if collecting:
        # a Files: entry ends at a blank line, a *Verify:* line, or a new heading
        if not ln.strip() or ln.lstrip().startswith("*Verify:*") or ln.startswith(("**Step", "#", "###")):
            blocks.append(" ".join(buf))
            buf, collecting = [], False
        else:
            buf.append(ln)
if buf:
    blocks.append(" ".join(buf))

seen, out = set(), []
for b in blocks:
    for tok in re.findall(r"`([^`]+)`", b):
        tok = tok.strip().rstrip(",.;")
        # Per document-schema.md a Files: entry contains ONLY backticked paths, so
        # accept any single token. Do NOT require "/" or "." — that silently drops
        # extension-less files like LICENSE, Makefile, Dockerfile.
        if not tok or " " in tok:
            continue
        # Reject obvious non-paths: a colon means it is prose or a label (e.g. a
        # backticked `Files:` used mid-sentence inside the entry), not a filename.
        if ":" in tok:
            continue
        if tok not in seen:
            seen.add(tok)
            out.append(tok)

print("\n".join(out))
PY
      ;;

    *) die_usage ;;
  esac
}

main "$@"
