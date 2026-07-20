# EGM — the Elephant-Goldfish Model for Claude Code

Spec-driven development as a Claude Code plugin. One context-rich **Elephant**
session grows a design document with you; fresh, isolated, read-only **Goldfish**
subagents try to tear it apart — **before any code is written**. You approve; a
*different* session builds it, one small reviewed commit per step.

Based on Dave Rensin's
[*Elephants, Goldfish, and the New Golden Age of Software Engineering*](https://drensin.medium.com/elephants-goldfish-and-the-new-golden-age-of-software-engineering-c33641a48874).
The method is restated in [`core/methodology.md`](core/methodology.md), so nothing
here depends on fetching the article.

> **The core bet:** `sizeof(docs) << sizeof(code)`. It is cheaper and more reliable
> to carry intent in a reviewed document than to make a model re-read the codebase.

## Install

```
/plugin marketplace add ./     # from the repo root (or an absolute path to it)
/plugin install egm
```

Then **restart Claude Code.** Commands and agents load on install, but **hooks
register at session start** — without a restart the No-Code guard is silently
inactive. (The plugin is copied to `~/.claude/plugins/cache/…` and pinned to a
commit, so after changing it: re-install, then restart again.)

## Commands

| Command | What it does |
| :--- | :--- |
| `/egm:init` | Detect this project's real test/lint/build commands → `.egm/config`. Run once. |
| `/egm:design <feature>` | Discover context → argue the approach (no code) → draft → three isolated reviewers → approved doc. |
| `/egm:build <feature>` | Implement the approved plan, one verified + reviewed commit per step. **Run in a fresh session.** |
| `/egm:fix <bug>` | Lightweight path: isolated diagnosis → failing test first → smallest fix → isolated review. |
| `/egm:drift [feature]` | Report where docs and code disagree about which files exist. Read-only. |
| `/egm:bootstrap <dir>` | Compress a subtree into a README hierarchy that `design` discovers through. |

## The loop

```
/egm:init                     once per project

/egm:design my-feature        ── Elephant session ──────────────────
  discover context (you need not know which files matter)
  argue the approach — code is blocked by a hook while you do
  draft to schema
  comprehension · critic · readiness  →  isolated, in parallel
  you approve                        →  doc committed, session ENDS

/egm:build my-feature         ── NEW session ───────────────────────
  works from the document alone
  per step: implement → verify → isolated code review → you accept → commit
```

`build` starts cold on purpose. If it cannot work from the document, the document
was not good enough — and that is worth discovering.

## What is actually enforced

Most of EGM is prompts, and prompts are advice. Being straight about which parts
are real is the point, so:

**Structural — holds without the model's cooperation:**
- The No-Code `PreToolUse` hook. During a design session it refuses source writes
  via `Edit`/`Write`/`MultiEdit`/`NotebookEdit`, and refuses writes to its own
  control files, so a session cannot quietly disarm itself.

**Deterministic helpers — correct when invoked, but invoked by discipline:**
- `scripts/egm-{branch,verify,diff,cap,manifest}.sh`. They make each check
  unambiguous and testable; they do not force the model to run them.

**Disciplines — prompt-encoded, best-effort:**
- The adversarial discussion, the approval gates, "reviewer inputs by path, never
  pasted text", the `fix` triviality gate.

### Known limitations

- **The guard does not match `Bash`.** A determined model can write source through
  a shell. It stops *accidents*, not adversaries — regex-guarding a shell is
  unsound in both directions, so we do not pretend to.
- **Reviewers inherit your project's `CLAUDE.md`.** Keep feature intent out of it,
  or it leaks into the "isolated" reviewers.
- **`drift` checks that files exist, not that code matches intent.**
- **`bootstrap` output is unverified generated prose.** Read it before trusting it;
  a wrong leaf README quietly propagates into rollups and into discovery.
- **`fix` review caps are per-invocation**, and `.egm/state.json` is git-ignored.

## Project state

Committed and shared: your design docs (`docs/designs/*.md`) and `.egm/config`.
Git-ignored and transient: `.egm/active`, `.egm/state.json`, `.egm/review/`
(`/egm:init` adds these). Keeping them ignored is load-bearing — review artifacts
must stay out of the tree hash that binds reviewed bytes to committed bytes.

## Testing

```bash
tests/scripts/run-tests.sh     # 54 assertions over the scripts + hook
```

The prompt layer cannot be unit-tested; [`tests/run.md`](tests/run.md) is the
manual procedure, and it also records what remains unverified.

## License

MIT — see [LICENSE](LICENSE).
