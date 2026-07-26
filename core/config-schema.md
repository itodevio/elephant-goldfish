# `.egm/config` schema

Written once by `/egm:init`, committed to the repo (shared project setup, like a
Makefile), and read by `/egm:build` and `/egm:fix` (via `scripts/egm-verify.sh`).

## Format

One `key: command` per line. The value (everything after the first `: `) is the
**verbatim command**, run through `sh -c`. Blank lines and lines beginning with
`#` are ignored.

```
# .egm/config — real commands for THIS project (edit via /egm:init)
trunk: main
test: pytest -q
typecheck: mypy .
lint: ruff check .
build: python -m build
run: python -m myapp
```

## Keys

| Key | Used by | Meaning |
| :--- | :--- | :--- |
| `trunk` | `egm-branch` | The trunk ref (default `main`). `base` is **always** `merge-base(trunk, HEAD)` — this is the single definition of `base` used by branch creation, the collision check, and diffs. |
| `test` | `build`, `fix` | Run the test suite (must exit non-zero on failure). |
| `typecheck` | `build` | Static type check, if any. |
| `lint` | `build` | Linter, if any. |
| `build` | `build` | Optional build/compile step. |
| `run` | testing-guide | How to run the app; surfaced in the reviewer's testing guide. |

`trunk` is a plain git ref, not a command. `test`, `typecheck`, `lint` and `build`
**must be executable commands** — `egm-verify` runs them via `sh -c`. `run` is the
one exception: it is only ever *quoted* into a reviewer's testing guide and is
never executed, so when a project has no single start command it may be a
human-readable instruction instead (e.g. "use the /egm:* slash commands").

A **missing** key does not silently degrade: `egm-verify run <key>` exits **4**,
which **halts the current build step** and surfaces at the human gate as
"verification incomplete."

## Safety (D7 / D19 of the design)

`.egm/config` is committed and its values are executed, so it is untrusted input.
`egm-verify` **echoes each command and asks for confirmation before its first
execution in a session** (and again if the command changed since last confirmed,
tracked by hash in `.egm/state.json`). Confirmation *surfaces* the command for a
human to read — it does not by itself neutralize hostile config.

## Notes

- Values may contain `:` (only the first `: ` delimits key from command).
- Constrain to single-line commands; chain with `&&` if needed.
