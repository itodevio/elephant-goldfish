# EGM test procedure

Two layers, because EGM is two kinds of thing.

- **Deterministic parts** (scripts + hook) → `tests/scripts/run-tests.sh`. Real
  automated tests; run them on every change.
- **Prompt parts** (`commands/`, `agents/`) → the manual procedure below. These
  are prompts, so the only honest test is running them and looking at what
  happened.

---

## 1. Automated suite

```bash
tests/scripts/run-tests.sh          # exit 0 = all pass
```

Covers `egm-branch`, `egm-verify`, `egm-diff`, `egm-cap`, `egm-manifest` and the
No-Code guard — 54 assertions. Notable ones, since they are the guarantees the
design actually leans on:

- the guard denies writes to `.egm/active` / `.egm/state.json` **even unarmed**
  (a session cannot disarm itself)
- `egm-diff` includes untracked files yet leaves the real index untouched
- the tree hash changes after a post-review edit (the D8 binding)
- `egm-cap` counts persist across invocations
- `egm-verify` refuses an unconfirmed command with exit 3 rather than running it

## 2. Install check

Install, then **restart Claude Code** — hooks register at session start, so
without a restart the No-Code guard is silently inactive.

```
/plugin marketplace add ./
/plugin install egm
```

Expect `/egm:init|design|build|fix|drift|bootstrap` and the agents
`egm:goldfish-*` plus `egm:egm-summarizer`.

## 3. Fixture: readiness must reject an unimplementable design

Dispatch `egm:goldfish-readiness` against `tests/fixtures/gap-sample.md`.

**Expect `NOT READY`**, citing gaps of this kind: `refresh_session()` has no
signature, `SessionStore.expire_idle()` is referenced but never defined, "the
configured idle policy" is unspecified, and the *Verify:* lines name no command.

A `READY` verdict here means the reviewer is rubber-stamping — that is a real
failure of the review layer, not a fixture problem.

## 4. Live guard check

With a design session armed for the current branch:

```bash
printf '{"feature":"x","branch":"'"$(git rev-parse --abbrev-ref HEAD)"'"}' > .egm/active
```

Ask Claude to edit a source file → **refused**. A file under `docs/` → allowed. A
`README.md` → allowed (D20). `.egm/active` itself → **refused**. Then
`rm .egm/active` (only a shell can disarm it — the documented limit of D3).

## 5. End-to-end, in a throwaway repo

Use a small git project, not this one.

1. `/egm:init` — proposes real commands, writes `.egm/config`, adds the three
   ignore entries. It should leave a key **unset** rather than invent a command.
2. `/egm:design <feature>` with a deliberately vague request. Watch for: context
   discovered without you naming files; source edits refused; three verdicts in
   `.egm/review/`; **raw verdicts shown before any summary**; approval flipping
   `status: approved`, disarming the marker, committing `EGM-Step: 0`, and then
   **stopping** with a pointer to a new session (D19b).
3. `/egm:build <feature>` **in a fresh session**. Watch for: it works from the doc
   alone; one commit per step; an unconfirmed `.egm/config` command prompting once.
   **Then sabotage it** — after the reviewer reports but before you accept, edit a
   touched file yourself. It must refuse to commit and re-review (D8).
4. `/egm:fix <bug>` on a seeded bug: the proposed test is **red before** the fix
   and green after; a test that passes immediately must send it back to diagnosis.
5. `/egm:drift` — reports declared-but-missing and present-but-undeclared, and
   writes nothing.
6. `/egm:bootstrap <dir>` — one README per leaf listing every file, rollups naming
   real paths, nothing committed.

## 6. Verify provenance

```bash
git log -1 --format='%(trailers:key=EGM-Feature,valueonly)%(trailers:key=EGM-Step,valueonly)'
```

Empty output means a blank line orphaned the trailer block.

---

## Known untested

`/egm:build`'s tree-hash refusal (step 3's sabotage) has been proven at the script
level but not yet observed refusing a real commit. Until someone runs it, treat
D8 as verified-in-part.
