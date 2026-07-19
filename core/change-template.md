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
Co-Authored-By: Claude <noreply@anthropic.com>
```

## Rules

- **ALL trailers form ONE contiguous block** at the very end — including
  `Co-Authored-By`. Git only treats the *last contiguous block* as trailers, so a
  single blank line anywhere in that block silently orphans everything above it.

  ```
  WRONG — EGM trailers are invisible to %(trailers):     RIGHT:
      EGM-Feature: note-search                               EGM-Feature: note-search
      EGM-Step: 1                                            EGM-Step: 1
                        ← blank line breaks it               Co-Authored-By: Claude <noreply@anthropic.com>
      Co-Authored-By: Claude <noreply@anthropic.com>
  ```

  This is easy to get wrong because appending `Co-Authored-By` after a blank line
  is a common habit, and because `git commit -m "msg" -m "EGM-Feature: x"` inserts
  blank lines between every `-m`. Use a **single `-m` with newlines**.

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
