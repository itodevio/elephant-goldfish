#!/usr/bin/env bash
# EGM regression suite — covers the deterministic parts: the four helper scripts,
# the manifest extractor, and the No-Code hook.
#
# The prompt files (commands/, agents/) cannot be tested here; they are exercised
# by the procedure in tests/run.md.
#
# Usage: tests/scripts/run-tests.sh        (exit 0 = all pass)

set -uo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SCRIPTS="$ROOT/scripts"
GUARD="$ROOT/hooks/no_code_guard.sh"
PASS=0; FAIL=0; CURRENT=""

section() { CURRENT="$1"; printf '\n\033[1m%s\033[0m\n' "$1"; }
eq() { # label expected actual
  if [ "$2" = "$3" ]; then printf '  ✅ %s\n' "$1"; PASS=$((PASS+1))
  else printf '  ❌ %s (expected %s, got %s)\n' "$1" "$2" "$3"; FAIL=$((FAIL+1)); fi
}
truthy() { # label condition-result(0/1)
  if [ "$2" = "0" ]; then printf '  ✅ %s\n' "$1"; PASS=$((PASS+1))
  else printf '  ❌ %s\n' "$1"; FAIL=$((FAIL+1)); fi
}

newrepo() { # -> prints path to a fresh git repo with .egm/config
  local d; d=$(mktemp -d)
  ( cd "$d"
    git init -q -b main .
    git config user.email t@t.t; git config user.name T
    mkdir -p .egm
    printf 'trunk: main\ntest: echo TESTS_OK\nlint: exit 7\n' > .egm/config
    printf '.egm/active\n.egm/state.json\n.egm/review/\n' > .gitignore
    echo hello > tracked.txt
    git add -A; git commit -qm init ) >/dev/null 2>&1
  printf '%s' "$d"
}

# ─────────────────────────────────────────────────────────────── egm-branch ──
section "egm-branch"
R=$(newrepo); cd "$R"
eq "base == HEAD on trunk" "$(git rev-parse HEAD)" "$("$SCRIPTS/egm-branch.sh" base)"
out=$("$SCRIPTS/egm-branch.sh" ensure widget); eq "ensure prints branch" "egm/widget" "$out"
eq "checked out" "egm/widget" "$(git rev-parse --abbrev-ref HEAD)"
"$SCRIPTS/egm-branch.sh" check widget >/dev/null 2>&1; eq "clean branch" 0 $?

echo x > b.txt; git add -A
git commit -qm "$(printf 'own\n\nEGM-Feature: widget\nEGM-Step: 1\n')" >/dev/null
"$SCRIPTS/egm-branch.sh" check widget >/dev/null 2>&1; eq "own feature ignored" 0 $?

echo y > c.txt; git add -A
git commit -qm "$(printf 'other\n\nEGM-Feature: gadget\nEGM-Step: 1\n')" >/dev/null
"$SCRIPTS/egm-branch.sh" check widget >/dev/null 2>&1; eq "foreign feature (proper trailers)" 1 $?
git reset -q --hard HEAD~1

echo z > d.txt; git add -A
git commit -qm "loose" -m "EGM-Feature: gadget" -m "EGM-Step: 1" >/dev/null
"$SCRIPTS/egm-branch.sh" check widget >/dev/null 2>&1; eq "foreign feature (loose -m trailers)" 1 $?
git reset -q --hard HEAD~1

echo w > e.txt; git add -A
git commit -qm "$(printf 'a fix\n\nEGM-Fix: some-bug\n')" >/dev/null
"$SCRIPTS/egm-branch.sh" check widget >/dev/null 2>&1; eq "EGM-Fix does not collide" 0 $?

echo dirty > f.txt
"$SCRIPTS/egm-branch.sh" ensure other >/dev/null 2>&1; eq "refuses dirty tree" 2 $?
rm -f f.txt; cd "$ROOT"; rm -rf "$R"

# ─────────────────────────────────────────────────────────────── egm-verify ──
section "egm-verify"
R=$(newrepo); cd "$R"
o=$("$SCRIPTS/egm-verify.sh" run test 2>/dev/null); eq "unconfirmed -> 3" 3 $?
eq "prints the command for a human" "echo TESTS_OK" "$o"
"$SCRIPTS/egm-verify.sh" confirm test >/dev/null 2>&1; eq "confirm" 0 $?
o=$("$SCRIPTS/egm-verify.sh" run test 2>/dev/null); eq "confirmed -> 0" 0 $?
echo "$o" | grep -q TESTS_OK; truthy "command actually executed" $?
"$SCRIPTS/egm-verify.sh" run nosuchkey >/dev/null 2>&1; eq "missing key -> 4" 4 $?
"$SCRIPTS/egm-verify.sh" confirm lint >/dev/null 2>&1
"$SCRIPTS/egm-verify.sh" run lint >/dev/null 2>&1; eq "failing command -> 1" 1 $?
echo 'NOT JSON' > .egm/state.json
"$SCRIPTS/egm-verify.sh" run test >/dev/null 2>&1; eq "malformed state -> re-confirm" 3 $?
cd "$ROOT"; rm -rf "$R"

# ───────────────────────────────────────────────────────────────── egm-diff ──
section "egm-diff"
R=$(newrepo); cd "$R"
echo changed >> tracked.txt; echo brandnew > newfile.txt
before=$(git status --porcelain)
err=$("$SCRIPTS/egm-diff.sh" write .egm/review/s1.diff 2>&1 >/dev/null); eq "write -> 0" 0 $?
eq "no stderr noise" "" "$err"
grep -q newfile.txt .egm/review/s1.diff; truthy "diff includes NEW (untracked) file" $?
grep -q tracked.txt .egm/review/s1.diff; truthy "diff includes modified file" $?
eq "git status unchanged" "$before" "$(git status --porcelain)"
eq "real index untouched" "" "$(git diff --cached)"
h1=$("$SCRIPTS/egm-diff.sh" treehash 2>/dev/null)
eq "treehash stable" "$h1" "$("$SCRIPTS/egm-diff.sh" treehash 2>/dev/null)"
"$SCRIPTS/egm-diff.sh" write .egm/review/s2.diff >/dev/null 2>&1
eq "review artifacts do not perturb hash" "$h1" "$("$SCRIPTS/egm-diff.sh" treehash 2>/dev/null)"
echo "post-review edit" >> tracked.txt
[ "$h1" != "$("$SCRIPTS/egm-diff.sh" treehash 2>/dev/null)" ]; truthy "treehash detects post-review edit (D8)" $?
cd "$ROOT"; rm -rf "$R"

# ────────────────────────────────────────────────────────────────── egm-cap ──
section "egm-cap"
R=$(newrepo); cd "$R"
eq "fresh counter is 0" "0" "$("$SCRIPTS/egm-cap.sh" get design:w)"
"$SCRIPTS/egm-cap.sh" inc design:w 3 >/dev/null; eq "inc 1/3" 0 $?
"$SCRIPTS/egm-cap.sh" inc design:w 3 >/dev/null; eq "inc 2/3" 0 $?
c=$("$SCRIPTS/egm-cap.sh" inc design:w 3); eq "inc 3/3 hits cap" 1 $?
eq "count at cap" "3" "$c"
eq "persists across invocations" "3" "$("$SCRIPTS/egm-cap.sh" get design:w)"
"$SCRIPTS/egm-cap.sh" reset design:w >/dev/null
eq "reset" "0" "$("$SCRIPTS/egm-cap.sh" get design:w)"
"$SCRIPTS/egm-cap.sh" inc build:w:1 5 >/dev/null
eq "counters independent" "0" "$("$SCRIPTS/egm-cap.sh" get design:w)"
cd "$ROOT"; rm -rf "$R"

# ───────────────────────────────────────────────────────────── egm-manifest ──
section "egm-manifest"
D=$(mktemp -d); mkdir -p "$D/docs/designs"
cat > "$D/docs/designs/t.md" <<'MD'
---
feature: thing
status: done
---
**Step 1 — Core (PR).**
Files: `src/a.py`, `LICENSE`, `Makefile`.
*Verify:* tests pass.

**Step 2 — More (PR).**
Files: `src/b.py`.
*Verify:* tests pass.
MD
eq "status"  "done"  "$("$SCRIPTS/egm-manifest.sh" status  "$D/docs/designs/t.md")"
eq "feature" "thing" "$("$SCRIPTS/egm-manifest.sh" feature "$D/docs/designs/t.md")"
paths=$("$SCRIPTS/egm-manifest.sh" paths "$D/docs/designs/t.md")
eq "extracts all paths across steps" "4" "$(echo "$paths" | wc -l | tr -d ' ')"
echo "$paths" | grep -qx LICENSE;  truthy "keeps extension-less LICENSE" $?
echo "$paths" | grep -qx Makefile; truthy "keeps extension-less Makefile" $?
# prose with backticks inside a Files: entry must not be read as a path
cat > "$D/docs/designs/u.md" <<'MD'
---
feature: u
status: done
---
**Step 1 — X (PR).**
Files: `src/a.py` (see the `Files:` convention).
*Verify:* ok.
MD
eq "rejects backticked prose tokens" "src/a.py" "$("$SCRIPTS/egm-manifest.sh" paths "$D/docs/designs/u.md")"
rm -rf "$D"

# ──────────────────────────────────────────────────────────── no-code guard ──
section "no-code guard"
R=$(newrepo); cd "$R"
mkdir -p docs src .egm/review; echo x > src/app.py
git add -A; git commit -qm src >/dev/null
git checkout -q -b egm/widget
fire() { printf '{"tool_name":"%s","tool_input":{"file_path":"%s"}}' "$1" "$2" | "$GUARD" >/dev/null 2>&1; echo $?; }
fire_nb() { printf '{"tool_name":"NotebookEdit","tool_input":{"notebook_path":"%s"}}' "$1" | "$GUARD" >/dev/null 2>&1; echo $?; }

eq "no marker: source allowed"          0 "$(fire Write "$R/src/app.py")"
eq "no marker: .egm/active DENIED"      2 "$(fire Write "$R/.egm/active")"
eq "no marker: state.json DENIED"       2 "$(fire Write "$R/.egm/state.json")"

printf '{"feature":"widget","branch":"egm/widget"}' > .egm/active
eq "armed: source blocked"              2 "$(fire Write "$R/src/app.py")"
eq "armed: Edit blocked"                2 "$(fire Edit  "$R/src/app.py")"
eq "armed: NotebookEdit blocked"        2 "$(fire_nb    "$R/src/nb.ipynb")"
eq "armed: docs/ allowed"               0 "$(fire Write "$R/docs/d.md")"
eq "armed: README.md allowed (D20)"     0 "$(fire Write "$R/src/README.md")"
eq "armed: .egm/review/ allowed"        0 "$(fire Write "$R/.egm/review/s.diff")"
eq "armed: outside repo allowed"        0 "$(fire Write "/tmp/elsewhere.py")"

printf '{"feature":"other","branch":"egm/other"}' > .egm/active
eq "other branch: source allowed"       0 "$(fire Write "$R/src/app.py")"
eq "other branch: control file DENIED"  2 "$(fire Write "$R/.egm/active")"

printf '{"feature":"widget","branch":"egm/widget"}' > .egm/active
eq "malformed payload allows"           0 "$(printf 'NOT JSON' | "$GUARD" >/dev/null 2>&1; echo $?)"
echo CORRUPT > .egm/active
eq "corrupt marker allows"              0 "$(fire Write "$R/src/app.py")"
cd "$ROOT"; rm -rf "$R"

# ───────────────────────────────────────────────────────────────── summary ──
printf '\n\033[1mRESULT: %d passed, %d failed\033[0m\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
