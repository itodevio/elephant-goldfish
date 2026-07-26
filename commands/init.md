---
description: Detect this project's real test/lint/build commands and write .egm/config (one-time setup for EGM).
argument-hint: (no arguments)
---

# /egm:init — capture this project's real commands

You are setting up EGM in **this** project. Goal: `.egm/config` should contain the
commands a human here would actually run, so `build` and `fix` verify with real
commands instead of guesses. Format and semantics: `core/config-schema.md`.

This command is **idempotent** — re-run it any time to update.

## Step 1 — Detect

Inspect the repo (read-only) and propose a value for each key. Look for:

| Evidence | Likely commands |
| :--- | :--- |
| `package.json` | its `scripts` block — prefer `npm test` / `npm run lint` / `npm run typecheck` / `npm run build`, or the pnpm/yarn/bun equivalent implied by the lockfile |
| `pyproject.toml` / `setup.cfg` / `tox.ini` | `pytest -q`, `mypy .` or `pyright`, `ruff check .` / `flake8`, `python -m build` |
| `Cargo.toml` | `cargo test`, `cargo clippy`, `cargo build` |
| `go.mod` | `go test ./...`, `go vet ./...`, `go build ./...` |
| `Gemfile` | `bundle exec rspec` / `rake test`, `bundle exec rubocop` |
| `Makefile` / `Justfile` | its `test` / `lint` / `build` targets — prefer these when present, they encode local conventions |
| CI config (`.github/workflows/*`, etc.) | **the most reliable source** — whatever CI runs is what actually gates this repo |

Rules:
- **Prefer what CI runs**, then a Makefile/Justfile target, then the ecosystem default.
- Only propose a key you found real evidence for. **Do not invent commands.** It is
  better to leave `lint` unset than to guess wrong — a missing key fails loudly at
  verification time rather than silently running the wrong thing.
- `run` is how a human starts the app; it is surfaced in reviewers' testing guides.
- `trunk` is a **git ref, not a command**. Detect via
  `git symbolic-ref --short refs/remotes/origin/HEAD` (strip the `origin/`), else
  the current default branch, else `main`.

## Step 2 — Confirm with the human (required)

Present the proposed config and use **`AskUserQuestion`** to confirm or correct it.
Show each key with the command and *why you chose it* (e.g. "from CI workflow
`test.yml`"). Let the human edit or drop any key.

Do not skip this gate. These commands will be **executed** later, and `.egm/config`
is committed — a wrong value here is a wrong value for everyone who clones.

## Step 3 — Write `.egm/config`

Write `key: command`, one per line, with a short header comment. Preserve any
existing keys the human did not change. Example:

```
# .egm/config — real commands for THIS project (managed by /egm:init)
trunk: main
test: pytest -q
lint: ruff check .
```

## Step 4 — Ignore the transient state (do not skip)

Ensure `.gitignore` contains these three entries, appending only the missing ones
(never duplicate, never reorder the user's file):

```
.egm/active
.egm/state.json
.egm/review/
```

**This is load-bearing, not tidiness.** `egm-diff` computes a worktree tree hash
that binds reviewed bytes to committed bytes; if these paths are tracked, the
review artifacts fold into that hash and it becomes self-referential and unstable.
`.egm/config` **is** committed — only these three are ignored.

## Step 5 — Report

Show the final `.egm/config`, note any key you deliberately left unset and why,
and confirm the ignore entries. If a key is unset, say plainly that verification
will be incomplete for that check.
