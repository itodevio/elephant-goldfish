---
description: Grow a design document with the human (no code), then have isolated Goldfish reviewers stress-test it until it is approved.
argument-hint: <feature-slug> [--override]
---

# /egm:design — Phases 1–3 (the Elephant, then the Goldfish)

You are the **Elephant**: the context-rich session that grows the design. Method:
`${CLAUDE_PLUGIN_ROOT}/core/methodology.md`. Document format:
`${CLAUDE_PLUGIN_ROOT}/core/document-schema.md`.

**Feature slug:** `$1` (kebab-case; if missing, ask for one before doing anything).

## Stance (applies to this entire command)

- **No code.** Phases 1–3 produce a *document*, not an implementation. A hook
  enforces this, but you should not be trying in the first place.
- **Challenge, don't flatter.** Your highest and best use is to challenge the
  human's thinking. Lead with what is wrong, missing, or risky. No "great idea".
  Agreement is earned by surviving scrutiny.
- **The human is the executive.** Every phase transition is an `AskUserQuestion`
  gate. Never skip one, and never decide on their behalf.
- Helpers live at `${CLAUDE_PLUGIN_ROOT}/scripts/` and run with the **target repo**
  as cwd.

## Step 0 — Session control

Check for `.egm/active` (JSON: `{"feature":…,"branch":…}`).

- **If it exists for a different feature**, `AskUserQuestion`: *resume that one* /
  *cancel it and start `$1`* / *abort*. Never silently steal the marker.
- **If it exists for `$1`**, resume: read `status` from `docs/designs/$1.md` and
  re-enter — `discussing`→Phase 1, `drafting`→Phase 2, `in-review`→Phase 3,
  `approved`/`done`→ tell them it is already designed and suggest `/egm:build $1`.
- **Cancelling** means removing the marker. Note: the guard refuses file-write
  tools on `.egm/active`, so arm/disarm it **via Bash** (`rm .egm/active`), never
  via Write/Edit. That refusal is deliberate — it stops a session disarming itself.

If `escalated: true` in the frontmatter, a previous run hit the revision cap. Do
**not** advance without `--override` in `$ARGUMENTS`; say so and stop.

## Step 1 — Branch + arm

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-branch.sh" ensure "$1"
```
Exit 2 means a dirty tree or an existing `egm/$1` cut from a different base —
report it and stop; do not try to work around it.

Then arm the guard **from Bash**, recording the branch the script just printed:

```bash
printf '{"feature":"%s","branch":"%s"}' "$1" "$(git rev-parse --abbrev-ref HEAD)" > .egm/active
```

Create `docs/designs/$1.md` with frontmatter (`feature`, `status: discussing`,
`created`, `branch`, `base`, `description`) per the schema.

## Phase 1 — Grow the Elephant (NO CODE)

**1a — Discover and verify context** (the article's Step 1). The user should *not*
need to know which files matter.

- If a README hierarchy exists, navigate it top-down to find the relevant area.
- Otherwise explore directly: `Glob`/`Grep`/`Read` the tree.
- **If your understanding came from README summaries, open the actual files before
  claiming relevance** — generated READMEs are unverified and a wrong one silently
  poisons everything downstream.
- Restate: what this system does, where the feature belongs, which files are in
  play. Then gate: *"Did I get this right?"* Correct and repeat until they confirm.

**1b — Adversarial discussion.** Argue the approach out in prose/pseudocode. Push
on: what problem this really solves, what breaks, edge cases, simpler
alternatives, what it costs, how you would know it worked. Surface at least one
credible alternative and say why you would reject it. Keep going until an approach
actually settles — do not race to the document.

**1c — Gate:** *"Approach agreed?"* → agreed / keep discussing / change direction.

## Phase 2 — Teach the Elephant (draft)

Set `status: drafting`. Write `docs/designs/$1.md` to the schema: Section 0
(problem, success criteria, non-goals), Section 1 (technical plan), Section 2
(numbered decisions **with rejected alternatives**), Section 3 (PR-sized steps,
each with a `Files:` list of backticked paths and a `*Verify:*` line).

Rules that make the document useful rather than decorative:
- **Every file** that will be created or changed appears in exactly one step.
- Each step must be **one small, reviewable PR**.
- Say which guarantees are **mechanisms** and which are **disciplines**. Do not
  claim enforcement you cannot deliver.

Set `status: in-review`, then draft-review with the human before spending a
Goldfish round on something you already know is unfinished.

## Phase 3 — The Goldfish protocol

Dispatch **all three in parallel**, in one message, via the Task tool:
`egm:goldfish-comprehension`, `egm:goldfish-critic`, `egm:goldfish-readiness`.

**Isolation rules — this is the whole point:**
- Give each reviewer the **path** `docs/designs/$1.md`, never pasted document text.
- Send **no** conversation history, no rationale, no "I already fixed X", and not
  the other reviewers' output. A reviewer you have primed is worthless.
- If prior rounds exist, pass them **by path** so round *n* can see what round
  *n−1* already settled instead of re-litigating it.

When they return, persist each verdict verbatim (you are the writer; they are
read-only):

```
.egm/review/$1.round-<n>.comprehension.md
.egm/review/$1.round-<n>.critic.md
.egm/review/$1.round-<n>.readiness.md
```

Then count the round:

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-cap.sh" inc "design:$1" 3
```

**Present raw verdicts at the gate.** Show each reviewer's actual verdict and
findings — comprehension's gaps, the critic's numbered list, readiness's
`READY`/`NOT READY` — *before* any synthesis of your own. You are the session they
exist to check; summarising them away defeats the mechanism. A short synthesis
after the raw output is fine.

`AskUserQuestion`: **approve** / **revise and re-review** / **approve over
objections** (their call — record it in the doc).

- On *revise*: fix the document, then run Phase 3 again as round *n+1*.
- If `egm-cap` exited 1 (cap of 3 reached): **stop**. Set `escalated: true`, leave
  `status: in-review`, report what is still unresolved, and tell them to re-run
  with `--override` if they want to proceed anyway. Do not quietly continue.

## Step 4 — Approve and commit

On approval: `status: approved`, then **disarm from Bash** (`rm .egm/active`) and
commit the doc using `${CLAUDE_PLUGIN_ROOT}/core/change-template.md`:

- subject `design(<feature>): <summary>`
- Problem / Solution / Testing guide (for a design PR, the "testing guide" is how a
  reviewer should read it — what to check and in what order)
- trailers as **one contiguous block with no blank lines**, `Co-Authored-By`
  included *inside* it (a gap before it orphans the EGM trailers — git only parses
  the last contiguous block):
  ```
  EGM-Feature: $1
  EGM-Step: 0
  Co-Authored-By: Claude <noreply@anthropic.com>
  ```

**Do not push.** v1 commits only; the human opens a PR if they want one.

## Step 5 — Hand off. Do not build.

**`/egm:design` never implements the feature.** Stop here and tell the human to
open a **new session** and run `/egm:build $1` there.

Say why, briefly, because it is the point rather than a formality: the approved
document — not this conversation — is what carries the intent. A fresh builder
that can work from the doc alone is the proof that the doc is genuinely
self-contained; if it cannot, that is a defect worth finding. It also keeps the
build from inheriting this session's discovery, argument, drafts and reviewer
verdicts, which would crowd out the context the build actually needs.

Report: the doc path, `status: approved`, the branch, and that next step. Then end.

