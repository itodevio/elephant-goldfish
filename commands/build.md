---
description: Implement an approved design one PR-sized step at a time — each verified, isolated-reviewed, and committed only if the reviewed tree is the committed tree.
argument-hint: <feature-slug>
---

# /egm:build — Phase 4 (implement with guardrails)

**Feature slug:** `$1` (if missing, list `docs/designs/*.md` with their `status`
and ask which).

## You are starting cold. That is deliberate. (D19b)

This command is meant to run in a **fresh session**, not the one that designed the
feature. So:

- **`docs/designs/$1.md` is the sole source of intent.** Read it fully before
  touching anything.
- **Assume no prior conversation exists** — because it doesn't. Do not infer intent
  you cannot find in the document.
- If the document is not sufficient to build from, **say so and stop**. That is a
  defect in the design (and evidence the comprehension review was too lenient), not
  something for you to paper over by guessing. Report exactly what is missing.

Reference material: `${CLAUDE_PLUGIN_ROOT}/core/document-schema.md`,
`${CLAUDE_PLUGIN_ROOT}/core/change-template.md`. Helpers live at
`${CLAUDE_PLUGIN_ROOT}/scripts/` and run with the **target repo** as cwd.

## Step 0 — Preconditions (do not work around these)

1. **Status.** Read the frontmatter.
   - `approved` → start at plan step 1.
   - `building` → **resume**: find the highest `EGM-Step: k` already committed for
     this feature and continue at `k+1`.
   - `discussing` / `drafting` / `in-review` → refuse: it is not approved. Send
     them to `/egm:design $1`.
   - `done` → refuse: already built.
   - `escalated: true` → refuse unless the human explicitly overrides.
2. **Branch.**
   ```bash
   "${CLAUDE_PLUGIN_ROOT}/scripts/egm-branch.sh" check "$1"
   ```
   Exit 1 means the branch carries another feature's commits — stop and report;
   do not try to untangle it yourself.
3. Set `status: building` in the doc.

## The loop — one plan step, one commit

For each Section-3 step **in order**, smallest reviewable unit first:

### 1. Implement
Create/modify exactly the files in that step's `Files:` list. Nothing else. If you
find yourself wanting to touch a file the step does not name, stop — either the
plan is wrong (report it) or you are doing a different step.

**One explicit exception: keep the README index current (D20).** If a directory you
touched has a `README.md` (i.e. `/egm:bootstrap` has been run here), update it in
the *same* step — add new files, drop deleted ones, correct the description if the
directory's purpose shifted.

This is not tidiness. `/egm:design` discovers context by reading those READMEs, so
a build that adds files without updating them leaves the next design working from
a description of a codebase that no longer exists — and `drift` cannot catch it,
because it checks file existence, not README accuracy.

Keep it narrow: only directories this step actually changed, and do not cascade
into parent rollups (refreshing those is a `/egm:bootstrap <dir>` job). If the repo
has no READMEs, skip this entirely — do not start a hierarchy that nobody asked for.

### 2. Verify
```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-verify.sh" run test        # and typecheck, lint
```
- **exit 0** → passed.
- **exit 1** → failed: fix and re-run. Do not proceed on a red step.
- **exit 3** → the command is unconfirmed. It prints the command; show it to the
  human via `AskUserQuestion`, and only on approval run
  `egm-verify.sh confirm <key>` and retry. **Never bypass this by running the
  command yourself** — `.egm/config` is committed, executable, untrusted input, and
  this gate exists so a human sees it once before it runs.
- **exit 4** → the key is missing: verification is INCOMPLETE. Say so plainly at
  the accept gate; do not silently treat the step as verified.

### 3. Review in isolation
```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-diff.sh" write .egm/review/$1.step-<k>.diff
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-diff.sh" treehash > .egm/review/$1.step-<k>.treehash
```
The hash goes in a **file under `.egm/review/`**, not `.egm/state.json` — the
No-Code guard denies writes to `state.json`, so recording it there would be
impossible. `.egm/review/` is allow-listed precisely so this works.
Dispatch **`egm:goldfish-code-reviewer`** with **paths only** — the diff file and
`docs/designs/$1.md`. Send no rationale, no "I know about X", no prior chat. A
reviewer you have primed is worthless.

Persist its verdict to `.egm/review/$1.step-<k>.round-<n>.md`, then:
```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-cap.sh" inc "build:$1:<k>" 5
```
For each finding: **fix it** or **rebut it** (say why it is wrong or out of scope).
Re-diff and re-review after fixes — round *n+1*, passing prior rounds by path.

If `egm-cap` exits 1 (cap of 5): **hard stop**. Report the unresolved findings and
escalate to the human. Do not quietly accept the step.

### 4. Accept gate
Show the human: what changed, the verification result (including any INCOMPLETE
check), and the reviewer's **raw** verdict before any summary of your own.
`AskUserQuestion`: accept / keep fixing / abort.

### 5. Commit — but only if the tree still matches
```bash
[ "$("${CLAUDE_PLUGIN_ROOT}/scripts/egm-diff.sh" treehash)" \
  = "$(cat .egm/review/$1.step-<k>.treehash)" ] || echo "TREE CHANGED SINCE REVIEW"
```
**It must match.** If it differs, the working tree changed after review — the bytes
you are about to commit are not the bytes that were reviewed. Do **not** commit:
re-run diff+review for the current tree. This binding is the whole point of the
review (D8).

Then delete the diff and treehash files and commit using `core/change-template.md`:

- subject `<type>(<feature>): <short summary>`
- **Problem / Solution / Testing guide** — the testing guide names the real
  `.egm/config` commands a reviewer should run, plus any manual check
- trailers as **one contiguous block at the very end**, nothing appended after it:
  ```
  EGM-Feature: $1
  EGM-Step: <k>
  ```
  A blank line inside the block, or an extra trailer after a gap, silently orphans
  the EGM trailers (git only parses the last contiguous block). Use a single `-m`
  with newlines, then confirm with
  `git log -1 --format='%(trailers:key=EGM-Step,valueonly)'` — empty means you broke
  it and the commit has no usable provenance.

**Never push.** v1 commits only; the human opens a PR if they want one.

## Finish

When every step is accepted, set `status: done` and report: the commits made (one
per step), anything left INCOMPLETE, and any findings that were rebutted rather
than fixed — so the human knows what was consciously not done.
