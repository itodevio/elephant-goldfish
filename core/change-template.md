# EGM change template (commit / PR message)

Every `/egm:build` step commit — and the `/egm:design` doc commit — uses this
structure. The **testing guide** is the point: it is what makes a small change
reviewable.

## Template

```
<type>(<feature>): <short summary>

Problem / Context:
<why this change exists — the step goal, in plain English>

Solution:
<what changed and which files; key decisions>

Testing guide (reviewer):
<the exact commands to run (from .egm/config) + any manual checks + expected
result — how a reviewer confirms this change is correct>

EGM-Feature: <feature-slug>
EGM-Step: <k>
```

## Rules

- **The trailers form ONE contiguous block at the very end**, with no blank lines
  inside it and **nothing appended after it**. Git only parses the *last*
  contiguous block as trailers, so a single blank line silently orphans everything
  above it:

  ```
  WRONG — invisible to %(trailers):        RIGHT:
      EGM-Feature: note-search                 EGM-Feature: note-search
      EGM-Step: 1                              EGM-Step: 1
                     ← blank line breaks it
      Some-Other-Trailer: x
  ```

  The usual causes are `git commit -m "msg" -m "EGM-Feature: x" -m "EGM-Step: 1"`
  (git inserts a blank line between every `-m`) and appending an extra trailer
  after a gap. Use a **single `-m` with newlines**, and keep any additional
  trailers inside the same block.

  Verify with `git log -1 --format='%(trailers:key=EGM-Feature,valueonly)'` — empty
  output means the block is malformed. (`egm-branch check` scans raw message lines
  so it still detects loose trailers, but standard git tooling will not.)
- **`EGM-Feature`** = the feature slug (matches the design doc's frontmatter).
- **`EGM-Step`** = the Section-3 step number. The **design doc commit is
  `EGM-Step: 0`**. Build steps are `1..n`.
- Trailers are provenance/metadata in v1 (no automated selection — that is v2
  `ship`); they still let humans trace any change back to its design step.
- The testing guide should name real `.egm/config` commands, not vague "run the
  tests."
