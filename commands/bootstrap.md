---
description: Compress a subtree into a reviewable README hierarchy (leaf → rollup → root), so context can be discovered from docs instead of by reading all the code.
argument-hint: <dir>  (required — never run on a whole repo by accident)
---

# /egm:bootstrap — build the README index

**Target directory:** `$1`. **Required.** If it is missing, ask — do not default to
the repo root. On a large repo that would dispatch a subagent per directory and
cost far more than anyone expected from a command they typed once.

The output is the index `/egm:design` discovers through: `sizeof(docs) <<
sizeof(code)` only pays off if the docs exist.

## Step 1 — Enumerate

```bash
git ls-files "$1"          # tracked files only
```
Tracked files are the right set: ignored, vendored and generated content is
excluded by whatever the project already ignores, for free. If the repo has **no
commits yet**, fall back to a filesystem walk skipping `.git`, `.egm`, and the
usual build/vendor directories.

Group the results by directory. A **leaf** is a directory that directly contains
files; a **parent** is one whose children are directories you are also describing.

## Step 2 — Leaves first (in parallel)

For each leaf directory, dispatch **`egm:egm-summarizer`**, telling it exactly two
things: the directory to read, and the `README.md` path to write.

Dispatch in **batches of at most 8**. Each summarizer reads only its own directory,
which is the whole point — the tree never lands in one context, and the work
parallelises.

Do **not** read the source files yourself to "help". If you do, you have recreated
the context blow-up this command exists to avoid.

## Step 3 — Roll up, bottom-up

Then, deepest parents first, dispatch a summarizer per parent that reads **only its
children's `README.md` files** — never their source. That is the compression step:
each level up reads docs, not code.

Require rollups to name **real paths** (D14). A rollup that only says "handles
storage" gives a reader nothing to open and nothing to check, which is exactly how
a wrong summary survives.

Finish with `$1` itself: a short overview of the subtree.

## Step 3b — Do not clobber human writing

`bootstrap` regenerates, which is destructive if someone hand-wrote a README.
Before overwriting a README that EGM did not generate, **ask** via
`AskUserQuestion`. The summarizer preserves human prose it finds and refreshes the
file list around it, but a wholesale regeneration can still lose work — and losing
someone's notes to replace them with generated text is a bad trade.

The summarizer holds `Write` (it must, to produce READMEs) and the No-Code guard is
not armed during `bootstrap`, so nothing structurally stops it writing elsewhere.
Give each dispatch exactly one `README.md` target and expect nothing else to change.

## Step 4 — Report, do not commit

Show the tree of READMEs written and anything the summarizers flagged as unclear.

**Do not commit automatically.** This is unverified, generated prose about someone's
codebase, and it becomes the thing future designs are discovered through — a human
should read it before it earns that authority. Say so, and suggest they skim the
leaves first, where errors originate.

## Honest limits — say these plainly if relevant

- **Nothing verifies accuracy.** A confidently wrong leaf README propagates into its
  rollups, and `/egm:drift` will not catch it (it checks that files *exist*, not
  that descriptions are *true*).
- **No cache.** Every run regenerates the subtree. Scope with `$1` rather than
  re-running the whole thing.
- **Ongoing maintenance is not this command's job.** `/egm:build` and `/egm:fix`
  keep the *leaves* current as they change files (D20). Use `bootstrap` for initial
  onboarding, or to refresh a subtree whose rollups have drifted.
