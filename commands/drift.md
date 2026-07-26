---
description: Report where design documents and the codebase have drifted apart — declared files that are missing, and files present but undeclared. Read-only.
argument-hint: [feature-slug]  (omit to check every design doc)
---

# /egm:drift — design vs. code

Compare what the design documents *say* exists against what is actually on disk.

**Scope:** `$1` if given, else every `docs/designs/*.md`.

**This command never writes.** It reports and suggests; reconciling is the human's
call. Do not "helpfully" create missing files or edit the doc.

## What it checks (and what it deliberately does not)

v1 checks **file existence only** (D13). It does *not* compare interfaces,
signatures or behaviour — diffing declared prose against real code across
languages is a research problem, and pretending otherwise would make this look
more authoritative than it is. Say so in the report if it seems relevant.

It also cannot tell you whether a file's *contents* match the design's intent, nor
whether a `bootstrap` README is accurate.

## Step 1 — Extract each doc's manifest

```bash
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-manifest.sh" status  docs/designs/<f>.md
"${CLAUDE_PLUGIN_ROOT}/scripts/egm-manifest.sh" paths   docs/designs/<f>.md
```

Parsing is done by the script, not by eye, so the result is deterministic.

## Step 2 — Declared but missing

For each declared path, check whether it exists. **Interpret the result by
`status`** — this is what separates a real finding from noise:

| status | a missing declared file means |
| :--- | :--- |
| `discussing` / `drafting` / `in-review` | nothing — the design is not finished |
| `approved` | **not built yet.** Expected. Suggest `/egm:build <feature>` |
| `building` | in progress; report which steps' files are still absent |
| `done` | **real drift** — the design claims it, the tree does not have it |

## Step 3 — Present but undeclared

**Scope this narrowly or the output is useless:** limit the search to the
directories named in the manifests. Against a whole repo, every unrelated file is
"undeclared" and the signal drowns.

```bash
git ls-files <dir>    # for each DISTINCT directory appearing in the manifest
```

Two traps, both of which produce garbage output if you miss them:

- **De-duplicate the directory list.** Several declared files usually share a
  directory; scanning it once per file reports every stray repeatedly.
- **A root-level declared file (`LICENSE`, `README.md`, `pyproject.toml`) has
  dirname `.`** — do **not** expand that to the whole repository, or every
  unrelated file in the tree becomes a "finding". For the root, consider only
  top-level tracked files:
  ```bash
  git ls-files . | grep -v /
  ```

Report tracked files in those directories that no manifest declares. Common
benign causes worth naming rather than flagging as faults: files that predate the
design, test fixtures, generated output.

## Step 4 — Report

Group by document. For each, give `status`, then the two lists, then a short
verdict — *in sync*, *not built yet*, or *drifted*. For each finding suggest the
reconciliation without performing it:

- declared but missing on a `done` design → the file was removed or never landed:
  update the doc, or restore the file
- present but undeclared → add it to the relevant step's `Files:`, or delete it if
  it was a stray

Close with the honest caveat: this proves the *files* line up, not that the code
does what the design says.
