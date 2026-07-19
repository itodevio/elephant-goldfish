# EGM design-document schema

Every `/egm:design` output (`docs/designs/<feature>.md`) conforms to this schema.
`goldfish-readiness` and `/egm:drift` parse against it.

## Frontmatter (YAML)

```yaml
---
feature: <slug>            # required; matches the filename and the EGM-Feature trailer
status: <enum>             # required; see the status enum below
created: <YYYY-MM-DD>      # required
branch: <git branch>       # the feature branch (egm/<feature>) the work lives on
base: <git ref>            # ALWAYS merge-base(trunk, HEAD); `trunk` comes from .egm/config
description: <one line>    # a deliberate one-line summary
escalated: <true|false>    # optional; set true when a capped review loop hard-stops
---
```

### `status` enum (the pipeline)

`discussing` → `drafting` → `in-review` → `approved` → `building` → `done`

- `discussing`/`drafting`/`in-review` — an in-progress design (arms No-Code).
- `approved` — review passed + human-approved; ready for `/egm:build`.
- `building` — `build` in progress (re-entrant: `build` resumes from here).
- `done` — all steps built and accepted.

## Body — Sections 0–3

- **Section 0 — The Problem.** 3–5 sentences in plain English, explicit success
  criteria, and explicit non-goals / v2 deferrals.
- **Section 1 — Technical Plan.** Components, data flows, and how they fit. State
  which guarantees are **structural** (scripts/hooks) vs **disciplines** (prompts).
- **Section 2 — Alternatives / Decisions.** Numbered `**Dn — …**` entries, each
  with the choice and the rejected options' rationale.
- **Section 3 — Implementation Plan.** An ordered list of **PR-sized steps**. Each
  step is one small, independently-reviewable commit and MUST carry a `Files:`
  entry (below). Include a build order, a verification plan, and any
  implementation-time confirmations.

## The `Files:` manifest convention (parsed by `drift`)

Each Section-3 step lists the files it creates/modifies. **Every file is written
as a backticked `` `path` `` token.** `/egm:drift` extracts the backticked tokens
from each step and ignores surrounding prose and parenthetical rationale — so the
list stays human-readable while remaining machine-parseable.

**Inside a `Files:` entry, use backticks for paths and nothing else.** Backticking
a term mid-sentence there (a key name, a label) makes it indistinguishable from a
filename and it will be reported as missing. Write such prose plainly, or keep it
out of the entry. Example:

```
**Step 4 — Helper scripts (PR).**
Files: `scripts/egm-branch.sh` (branch + collision), `scripts/egm-diff.sh`
(new-file-aware diff), `scripts/egm-cap.sh`, `scripts/egm-verify.sh`.
*Verify:* unit tests per script.
```

A file whose *creation* is in one step but which is *finalized* later should be
noted as such (it may appear in two steps; only its creation counts for coverage).
