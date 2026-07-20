---
description: Fix a bug the EGM way — isolated diagnosis, a failing test first, then the smallest change that turns it green.
argument-hint: <bug description | issue URL | repro steps>
---

# /egm:fix — the lightweight path

**The bug:** `$ARGUMENTS` (if empty, ask for a description, an issue URL, or repro
steps before doing anything).

This is the small-scale path: no design document, no No-Code marker. The rigour
comes from the *flow* — diagnose in isolation, prove the bug with a red test,
then make the smallest change that turns it green.

Helpers: `${CLAUDE_PLUGIN_ROOT}/scripts/`. Template:
`${CLAUDE_PLUGIN_ROOT}/core/change-template.md`.

## Step 0 — Don't collide with a design in progress

If `.egm/active` exists **for the current branch**, a design session owns this
tree. `AskUserQuestion`: pause that design (remove the marker from a shell) and
proceed, or abort the fix. Do not silently work around it.

If the marker is for another branch, ignore it and continue.

## Step 1 — Triviality gate (be honest here)

Decide whether this is really a *fix*. Redirect to `/egm:design` when the change
would add a feature, change an interface others depend on, alter data formats or
storage, or needs decisions someone should review as a design.

This gate is a **judgement, not a mechanism** — nothing enforces it. So when it is
borderline, say why you think it is small and let the human overrule you. Smuggling
architecture through `fix` is the failure mode this exists to prevent.

## Step 2 — Isolated diagnosis (do this before forming a theory)

Dispatch **`egm:goldfish-diagnostician`** with the bug report and the repo path.

**Send it no theory of your own** — not your hunch, not "I think it's in
`store.py`", not what you already tried. Its entire value is reaching an
independent conclusion so it can contradict you. A primed diagnostician just
launders your assumption back to you.

It is read-only and **cannot run anything**, so it returns a *proposed* failing
test. Running that test is your job.

## Step 3 — Red first (non-negotiable)

Write the proposed test, then:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-verify.sh" run test
```

- **exit 1 (fails)** → good. Confirm it fails *for the stated reason*, not from a
  typo or an import error. A test that fails for the wrong reason proves nothing.
- **exit 0 (passes)** → **stop.** The test does not reproduce the bug. Either the
  diagnosis is wrong or the bug is elsewhere. Say so and re-diagnose. Do not
  proceed to "fix" something you have not reproduced.
- **exit 3** → unconfirmed command: show it to the human, get approval, then
  `egm-verify.sh confirm test`. Never run the command directly to dodge this gate.
- **exit 4** → no `test` key. You cannot do failing-test-first without a test
  command. Tell them to add one via `/egm:init`, and stop.

Show the human the red test before changing any source.

## Step 4 — Smallest change to green

Make the **minimal** change that fixes the root cause the diagnostician found —
not the surrounding cleanup you noticed, not the refactor you would prefer. Then
re-run `egm-verify.sh run test` and expect **exit 0**, with the whole suite green,
not just the new test.

**If the fix added or removed a file** in a directory that has a `README.md`,
update that README in the same commit (D20) — the README hierarchy is what
`/egm:design` discovers through, and a stale one silently misleads the next design.
A fix that only edits existing files usually needs no README change.

If it does not go green, you have not understood the bug. Go back to Step 2 rather
than piling on changes.

## Step 5 — Isolated review

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-diff.sh" write .egm/review/fix-<slug>.diff
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-diff.sh" treehash > .egm/review/fix-<slug>.treehash
```
`<slug>` is a short kebab-case identifier you derive from the bug (e.g.
`search-case-sensitivity`); it keys both the review files and the cap counter.
The hash goes in a file under `.egm/review/`, not `.egm/state.json` — the guard
denies writes to `state.json`.

Dispatch **`egm:goldfish-code-reviewer`** with **paths only** (the diff file). Send
no rationale and no prior chat. Persist its verdict to
`.egm/review/fix-<slug>.round-<n>.md`, then count the round:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-cap.sh" inc "fix:<slug>" 5
```

Fix or rebut each finding, re-diff, and re-review as round *n+1*. On `egm-cap`
exit 1, **hard stop** and escalate to the human. Note that `fix` caps are
**per invocation** — a fresh `/egm:fix` starts a new budget, by design (D10).

## Step 6 — Accept and commit

Show the human the change, the red→green evidence, and the reviewer's **raw**
verdict before any summary of your own. `AskUserQuestion`: accept / keep fixing /
abort.

On accept, re-run `egm-diff.sh treehash` — **it must equal
`.egm/review/fix-<slug>.treehash`.** If it differs, the tree changed after review;
re-diff and re-review rather than committing bytes nobody reviewed. Then delete the
diff and treehash files and commit per the change template:

- subject `fix(<area>): <what was wrong>`
- Problem / Solution / Testing guide — the testing guide names the test that was
  red and is now green
- provenance as a contiguous block at the end:
  ```
  EGM-Fix: <slug>
  ```

**Use `EGM-Fix:`, never `EGM-Feature:`.** A fix is not a feature step, and
`egm-branch check` flags foreign `EGM-Feature` values — tagging a fix as a feature
would make it look like a branch collision on any feature branch it lands on.

**Never push.**
