---
feature: egm
status: done
created: 2026-07-18
branch: main
base: main
description: An Elephant-Goldfish Model plugin for Claude Code (spec-driven dev).
---

# Design: EGM — an Elephant-Goldfish Model plugin for Claude Code

> Revised after the Step-3 gate: the plugin's own Goldfish reviewed this spec and
> found the previous draft's "structural guarantees" claim was largely false. This
> revision **demotes the overclaim and simplifies** rather than adding machinery.
> Method distilled in `core/methodology.md` (incl. the article's nine steps):
> https://drensin.medium.com/elephants-goldfish-and-the-new-golden-age-of-software-engineering-c33641a48874

---

## What is actually enforced (read this first)

EGM ships mostly as **prompt files** a model executes. Being honest about what
that can and cannot guarantee is the point of the framework, so:

- **Structural — holds without the model's cooperation:** exactly one thing, the
  `PreToolUse` No-Code hook. It fires on `Edit|Write|MultiEdit|NotebookEdit`
  regardless of what the model intends, and it **denies writes to its own control
  files** (`.egm/active`, `.egm/state.json`) so it cannot be disarmed with the
  file-write tools. **Limit:** it does not match `Bash`, so a model with shell can
  still `rm .egm/active` or write source. It stops *accidental* writes; it is not
  a sandbox and not proof against a determined model.
- **Deterministic helpers — correct when invoked, but invoked by discipline:**
  `scripts/*.sh` (`egm-branch`, `egm-verify`, `egm-diff`, `egm-cap`). They remove
  *ambiguity and drift* in how a check is performed; they do **not** force the
  model to perform it. A model that skips `egm-cap` and loops seven times defeats
  the cap. We previously called these "structural" — that was wrong.
- **Disciplines — prompt-encoded, best-effort:** the adversarial discussion, the
  `AskUserQuestion` gates, "reviewer inputs by path, not pasted text," the `fix`
  triviality gate, and the Elephant surfacing raw reviewer verdicts.

Everything below labels which of the three it is. Where a guarantee cannot be
made, the doc says so instead of dressing a discipline in a script.

---

## Section 0 — The Problem

Generative AI writes code faster than humans can design it, so the reasoning
behind a change lives only in a throwaway chat and evaporates. EGM makes a
**human-reviewed design document** the authoritative artifact — one context-rich
"Elephant" session grows it; fresh, isolated, read-only "Goldfish" subagents test
that it stands on its own *before* code is written.

**Success criteria**

1. From a feature request — even one where the user does not know the files —
   `design` discovers the relevant context and produces an adversarially-reviewed,
   human-approved design doc without writing code.
2. Every review runs in a **fresh subagent** with read-only tools, handed inputs by
   file path. Isolation is structural in the sense that the subagent has its own
   context; the "inputs by path" rule and the surfacing of raw verdicts are
   disciplines. Disclosed residual: a project's own `CLAUDE.md` is inherited (D4).
3. During design, the No-Code hook **blocks accidental source writes** via the
   file-write tools and cannot be disarmed through those tools. Shell writes are
   out of scope (D3).
4. `build` implements the plan as small per-step commits, each verified against the
   project's real commands and reviewed in isolation, with the reviewed tree bound
   to the committed tree (D8).
5. `fix` handles bugs lightly: isolated diagnosis → failing-test-first → minimal
   fix → isolated review, no design doc.
6. `drift` reports file-level design/code divergence; `bootstrap` compresses a
   subtree into a reviewable README hierarchy.
7. Installed as a standard Claude Code plugin, and reviewed by its own Goldfish at
   the Step-3 gate before the rest is built.

**Deferred to v2 / non-goals**

- `ship` (stacked PRs) and `list`; interface-level `drift`; a `bootstrap` cache;
  multi-tool support; auto-injected `CLAUDE.md`; dashboards; per-file attribution;
  concurrent design sessions (one `.egm/active` repo-wide).
- Any claim that the No-Code guard is unskippable, or that helper scripts are
  enforced. Cross-invocation capping for `fix` (it has no durable identity — v1
  caps `fix` per invocation and says so).
- Verifying README *accuracy*; bounding the Elephant's context (see Limitations).

---

## Section 1 — Technical Plan

### Personas → primitives

| Role | Primitive | Notes |
|---|---|---|
| **Elephant** | main session | Orchestrates; holds the design conversation; invokes helpers. |
| **Goldfish** | subagents, `tools: Read, Grep, Glob` | Own context; read-only; inputs by path (discipline). |
| **Human** | `AskUserQuestion` gates | Approves. Sees raw reviewer verdicts (discipline; the subagent's raw return is also in the transcript). |

### Components

1. **Commands** (`commands/*.md`): `init`, `design`, `build`, `fix`, `drift`,
   `bootstrap`.
2. **Read-only Goldfish** (`agents/*.md`): `goldfish-comprehension`,
   `goldfish-critic`, `goldfish-readiness`, `goldfish-code-reviewer`,
   `goldfish-diagnostician`.
3. **One writer subagent** (`agents/egm-summarizer.md`): `tools: Read, Grep, Glob,
   Write`. `bootstrap` needs an agent that *writes* a README; the read-only
   Goldfish structurally cannot, and having the Elephant write them all would pull
   every subtree into the context `bootstrap` exists to protect.
4. **No-Code guard** (`hooks/`): the only structural mechanism.
5. **Helper scripts** (`scripts/*.sh`): deterministic, invoked by discipline.
6. **Core specs** (`core/*.md`) and **State** (below).

### State

| Path | Committed? | Contents |
|---|---|---|
| `docs/designs/<feature>.md` | yes | frontmatter + Sections 0–3 (see `core/document-schema.md`) |
| `.egm/config` | yes | real project commands + `trunk` (see `core/config-schema.md`) |
| `.egm/active` | no (git-ignored) | `{"feature":"<slug>","branch":"<ref>"}` — JSON, so branch names containing `/` or `@` are unambiguous |
| `.egm/state.json` | no (git-ignored) | see schema below |
| `.egm/review/` | no (git-ignored) | transient diffs + per-round verdicts |

`.egm/state.json` (normative):

```json
{
  "caps":      { "design:<feature>": 2, "build:<feature>:<k>": 1, "fix:<slug>": 0 },
  "confirmed": { "<sha256-of-command-string>": true }
}
```
Scripts create the file if absent; a malformed file is reported and treated as
empty (never silently overwritten). Single-writer assumption — concurrent EGM
sessions are a non-goal.

**The review tree hash does NOT live here.** An earlier draft put it in
`state.json`, which was unimplementable: `egm-diff` only *prints* the hash, no
script has a `record` subcommand, and the No-Code guard denies writes to
`state.json` — so the D8 binding had no possible writer. It is instead written by
redirect to **`.egm/review/<feature>.step-<k>.treehash`**, which the guard
allow-lists and the model can write directly:

```bash
egm-diff.sh treehash > .egm/review/<feature>.step-<k>.treehash   # at review time
[ "$(egm-diff.sh treehash)" = "$(cat .egm/review/<feature>.step-<k>.treehash)" ]  # before commit
```

**Confirmation lifetime.** `confirmed` is keyed by `sha256(command)` in a
persisted file, so a confirmation lasts **until that command's text changes** —
not until the invocation ends. Editing `.egm/config` re-prompts; re-running
`/egm:build` does not. (An earlier D18 said "per invocation", which contradicted
this schema; the schema is what ships.)

### Helper script contracts (normative)

| Script | Invocation | stdout | Exit |
|---|---|---|---|
| `egm-branch.sh` | `ensure <feature>` / `check <feature>` | branch name / collision report | `0` ok, `1` collision, `2` dirty tree or bad trunk |
| `egm-verify.sh` | `run <key>` / `confirm <key>` | `run`: the command echoed, then its output. `confirm`: the recorded command | `0` pass/recorded, `1` fail, `3` **needs confirmation** (see below), `4` key missing |
| `egm-diff.sh` | `write <out-path>` / `treehash` | path written / tree hash | `0` ok, `1` git error |
| `egm-cap.sh` | `get <name>` / `inc <name> <limit>` / `reset <name>` | current count | `0` ok, `1` at/over cap. `inc` increments **then** compares, and the counter still advances when it returns 1 |
| `egm-manifest.sh` | `paths <doc>` / `status <doc>` / `feature <doc>` | `paths`: one path per line, de-duplicated; `status`/`feature`: the frontmatter value | `0` ok, `1` unreadable doc |

- **How commands reach the scripts.** The plugin is installed from its own repo
  but runs inside a *target* project, so commands invoke helpers by absolute
  plugin path: **`${CLAUDE_PLUGIN_ROOT}/scripts/egm-*.sh`**, executed with the
  target repo as cwd. Nothing is copied into the target project. (Confirmation
  **C5** — verify the variable is populated at runtime; fallback: resolve the
  plugin root from the command file's own location.)
- **`trunk`** comes from `.egm/config` (`trunk: main` by default). `base` is
  always `merge-base(trunk, HEAD)` — one definition, everywhere.
- **`egm-verify` cannot prompt.** A script run through Bash has no human at stdin.
  So it exits **3** with the command on stdout when a command's hash is not in
  `confirmed`; the *Elephant* then raises `AskUserQuestion`, and on approval calls
  `egm-verify confirm <key>` to record the hash. The confirmation is therefore a
  **discipline** with a deterministic hand-off, not a structural gate.
- **`egm-diff`** builds a **throwaway index** (`GIT_INDEX_FILE`) from HEAD +
  `add -A` and diffs against that, so new files appear in the diff while the real
  index is never touched. (The original `git add -N` + reset plan was dropped: it
  mutates the real index and can collide with the subsequent commit.) It also
  emits the worktree tree hash; `build` **refuses to commit if the tree hash
  changed since review**, binding reviewed bytes to committed bytes (D8).
  **Requires** `.egm/active`, `.egm/state.json`, `.egm/review/` to be git-ignored
  (done by `init`) — otherwise review artifacts fold into the tree hash and make
  it self-referential.
- **`egm-cap`** takes the limit explicitly (`inc <name> <limit>`) so the policy
  (3 for design revisions, 5 for code review) lives in the command that owns the
  loop rather than hidden in the script.
- **"Fails loudly"**: a missing `.egm/config` key (`egm-verify` exit 4) **halts the
  step** and surfaces at the human gate as verification-incomplete. It never
  silently continues.

### Data flow — `init`

```
/egm:init
  ├─ inspect package.json / pyproject.toml / Cargo.toml / go.mod / Makefile / …
  ├─ propose test/typecheck/lint/build/run + trunk → AskUserQuestion confirm
  └─ write .egm/config; gitignore .egm/active, .egm/state.json, .egm/review/
```

### Data flow — `design`

```
/egm:design <feature>
  ├─ existing .egm/active? → resume / cancel / switch
  │     resume reads `status`: discussing→P1, drafting→P2, in-review→P3,
  │     approved|done→already designed (offer /egm:build)
  ├─ egm-branch ensure <feature>  → egm/<feature> from base=merge-base(trunk,HEAD);
  │     exit 2 if the tree is dirty or an existing branch has a different base
  ├─ arm .egm/active   ← No-Code hook armed for this branch
  ├─ create docs/designs/<feature>.md (status: discussing)
  │
  ├─ PHASE 1  (hook blocks source writes)
  │     ├─ 1a discover context: README hierarchy if present, else grep/glob/read.
  │     │     If README-derived, confirm relevance against the ACTUAL files (D14).
  │     ├─ 1b adversarial discussion until an approach settles
  │     └─ 1c gate: "approach agreed?"
  ├─ PHASE 2  draft to schema (status: drafting → in-review)
  ├─ PHASE 3  dispatch comprehension + critic + readiness in parallel (by path)
  │     ├─ write each verdict to .egm/review/<feature>.round-n.<reviewer>.md and
  │     │     pass prior rounds by path, so round n sees what n-1 already settled
  │     ├─ present raw verdicts at the gate → approve / revise / re-review
  │     └─ egm-cap design:<feature> (3); on cap → `escalated: true`, status stays
  │           in-review; advancing requires `/egm:design <feature> --override`,
  │           which clears `escalated` AND resets the cap counter (otherwise the
  │           next round is instantly capped again); it grants a fresh budget, not
  │           unlimited rounds
  └─ approve → status: approved; disarm; commit the doc (EGM-Step: 0; no push)
       → then STOP. Tell the human to run /egm:build in a NEW session (D19).
         `design` never builds.
```

### Data flow — No-Code hook (the one structural mechanism)

`PreToolUse(Edit|Write|MultiEdit|NotebookEdit)` → `hooks/no_code_guard.sh`, given
stdin JSON (`.tool_name`, `.tool_input.file_path`; notebook path for
`NotebookEdit`). Paths are normalized to repo-relative before matching.

- **Deny always** (regardless of marker): `.egm/active`, `.egm/state.json` — the
  guard's own control files. This closes the self-disarm hole.
- **Allow** if `.egm/active` is absent, or its `branch` ≠ the current branch.
- **Allow** if the path is under `docs/` or `.egm/review/`, or basename `README.md`.
- **Block** (exit 2 + stderr) otherwise.

Flat and stateless by design: no TTL, no heartbeat, no staleness carve-out. The
previous draft's four interacting rules created more exploitable seams than they
closed, while guarding a deterrent that shell can bypass anyway. An abandoned
marker is cleared with `/egm:design <feature>` → cancel, or `rm .egm/active`.

### Data flow — `build`

```
/egm:build <feature>          ← run in a FRESH session, not the Elephant's (D19)
  ├─ treat docs/designs/<feature>.md as the SOLE source of intent; assume no
  │     prior conversation exists. If the doc is not enough to build from, that is
  │     a defect in the doc — report it, do not reconstruct it from memory.
  ├─ require status ∈ {approved, building}; `building` ⇒ resume at k+1, where k is
  │     the highest EGM-Step trailer found in base..HEAD for this feature (git is
  │     the source of truth — .egm/state.json is git-ignored and may be absent)
  ├─ egm-branch check <feature> (exit 1 ⇒ branch carries another feature)
  ├─ status: building
  ├─ FOR EACH plan step k:
  │     ├─ implement that step's Files:
  │     ├─ egm-verify run test|typecheck|lint  (exit 3 ⇒ ask + confirm; 4 ⇒ halt)
  │     ├─ egm-diff write .egm/review/<feature>.step-k.diff
  │     │     egm-diff treehash > .egm/review/<feature>.step-k.treehash
  │     ├─ goldfish-code-reviewer by PATH; verdicts to
  │     │     .egm/review/<feature>.step-k.round-n.md
  │     │     egm-cap build:<feature>:k (5); on cap → hard stop + escalate
  │     ├─ accept gate → egm-diff treehash MUST equal the .treehash file, else redo
  │     └─ commit (change-template msg + EGM-Feature/EGM-Step: k); never push
  └─ all accepted → status: done
```

### Data flow — `fix`

```
/egm:fix <description | issue URL | repro>
  ├─ if .egm/active is on THIS branch → offer pause/cancel first (discipline)
  ├─ triviality gate (soft): structural? → /egm:design
  ├─ goldfish-diagnostician (read-only) → root cause + a PROPOSED failing test
  ├─ Elephant writes the test → egm-verify run test (CONFIRM RED)
  ├─ minimal fix                → egm-verify run test (expect GREEN)
  ├─ egm-diff write + treehash (same D8 binding as build); goldfish-code-reviewer
  │     by PATH; egm-cap fix:<slug> (5), <slug> derived from the bug description
  └─ accept gate
```
`fix` caps are **per invocation** (it has no durable identity) — stated, not
claimed otherwise.

### Data flow — `drift` and `bootstrap`

```
/egm:drift [feature]
  ├─ parse each doc's per-step `Files:` backticked path tokens
  ├─ scope = the union of directories named in the manifests (not the whole repo)
  └─ report declared-but-missing and present-but-undeclared; SUGGEST fixes only —
     drift never writes.

/egm:bootstrap <dir>            (dir required)
  ├─ enumerate git-tracked files under <dir> (filesystem walk if no commits)
  ├─ LEAF dirs: egm-summarizer (Write-capable) reads ONLY that dir → README.md
  ├─ PARENT dirs bottom-up: summarizer reads ONLY child READMEs → rollup; a rollup
  │     MUST carry the leaf file paths it covers, so Phase-1 discovery has
  │     something concrete to confirm against (D14)
  └─ subtree root overview
```
Regenerates each run (no cache). Output is unverified LLM text and **must be
human-reviewed**.

**Overwrite policy.** `bootstrap` clobbers generated READMEs, which is destructive
if a human wrote one. So: `egm-summarizer` preserves human-authored prose it finds
in an existing README and refreshes the file list around it, and `bootstrap` gates
on `AskUserQuestion` before overwriting READMEs it did not generate. The summarizer
holds `Write` while the No-Code guard is *not* armed, so it is additionally
constrained to writing exactly one `README.md` per dispatch and nothing else.

### Distribution

Standard plugin: `.claude-plugin/plugin.json` + `.claude-plugin/marketplace.json`.
Commands/agents/hooks are auto-discovered from their directories (confirmed: the
manifest does not enumerate them). Install: `/plugin marketplace add ./` then
`/plugin install egm`.

---

## Section 2 — Decisions

**D1 — Goldfish = subagents.** A subagent's own context window is the isolation
the method needs, automatably.

**D2 — Six commands** (`init`, `design`, `build`, `fix`, `drift`, `bootstrap`);
`ship`/`list` are v2.

**D3 — No-Code = one honest hook.** Structural over the file-write tools, and it
denies writes to its own control files so it cannot be disarmed that way. It does
**not** match `Bash` (a shell blacklist is unsound in both directions and fires
false positives on read-only `>` comparisons). It stops accidental writes; a model
with shell can bypass it. Stated, not hidden.

**D4 — Stance in prompts + opt-in `CLAUDE.md` snippet, never auto-injected**
(subagents inherit `CLAUDE.md`; injection would leak into every Goldfish — the one
disclosed residual leak).

**D5 — Helper scripts are deterministic, not enforced.** They exist so a check is
performed *the same way every time* and so the tricky bits (new-file diffs,
merge-base, hashing) are written once and unit-tested — not because they compel
the model. The previous draft claimed otherwise; the Step-3 gate caught it.

**D6 — Flat No-Code rule.** Marker present + branch matches ⇒ block. No TTL,
heartbeat, or staleness machine: those four interacting rules produced two live
exploits (age-out during an active session, and a `status` carve-out writable
through the allow-list) while protecting a deterrent shell already bypasses. YAGNI.

**D7 — `.egm/config` is committed and executed, so confirm-before-first-exec** via
the `egm-verify` exit-3 hand-off. A `trunk` key removes the undefined-trunk
ambiguity. Confirmation *surfaces* a command for a human to read; it does not
neutralize hostile config.

**D8 — PR-sized steps; the reviewed tree is bound to the committed tree.**
`egm-diff` records a worktree tree hash at review time and `build` refuses to
commit if it changed — closing the "edit after review" hole. `build` never pushes.

*How much this actually buys (kept deliberately, with eyes open):* the window it
guards is real — the fix-or-rebut loop edits code **after** the reviewer saw it, so
a step that fixes a finding and commits without re-reviewing commits unreviewed
bytes. But the check is **invoked by the same discipline that would have prevented
the problem**: a model obedient enough to compare the hash was probably obedient
enough to re-review, and a determined one simply skips both. So it does not defend
against a bad actor, and it only catches an oddly specific partial compliance.
Its real value is narrower than "binding" suggests: **it surfaces the divergence to
the human at the accept gate** — the one moment a person is actually looking, and
the one participant whose attention is not defeated by the same failure mode. Kept
because that costs one subcommand and one file; a future maintainer who wants the
complexity gone should also delete the claim in success criterion 4, not just the
mechanism.

**D9 — Reviewer isolation is a fresh read-only context; the rest is discipline.**
Inputs by path and raw-verdict surfacing are prompt-level. Verdicts are persisted
to `.egm/review/` so rounds accumulate instead of relying on the Elephant's memory.

**D10 — Caps: `design` and `build` persist counts in `.egm/state.json`; `fix` is
per-invocation.** Honest scope — `.egm/state.json` is git-ignored, so a fresh clone
resets counts; the durable escalation signal is `escalated: true` in the committed
design doc, cleared only by `--override`.

**D11 — Provenance trailers + a foreign-trailer detector.** Commits carry
`EGM-Feature`/`EGM-Step` (doc = `EGM-Step: 0`). `egm-branch check` flags a
different `EGM-Feature` in `base..HEAD`. This detects foreign commits; it is *not*
a guarantee of one-feature-per-branch, since untrailered hand-commits are invisible.

**D12 — Lightweight `fix`**, keeping isolated diagnosis + failing-test-first. It
writes source outside the hook and its triviality gate is soft — a disclosed,
deliberate exception. Fix commits are tagged **`EGM-Fix: <slug>`**, never
`EGM-Feature:` — a fix is not a feature step, and `egm-branch check` flags foreign
`EGM-Feature` values, so tagging a fix as a feature would look like a branch
collision on whatever feature branch it lands on. A red test that passes on the
first run is treated as a failed reproduction and sends the flow back to diagnosis
rather than forward to a "fix".

**D13 — `drift` v1 = file existence, scoped to manifest directories, report-only.**

**D14 — README-derived discovery is confirmed against actual files**, and rollups
must list the leaf paths they cover so there is something concrete to confirm.

**D15 — The Step-3 gate.** The real Goldfish review this doc before Step 4+.
(They did; this revision is the result.)

**D16 — Agent output contract** (so the loops can branch deterministically):
`goldfish-comprehension` ends with `GAPS: none` or a numbered list;
`goldfish-readiness` ends with `READY` or `NOT READY` + numbered blockers;
`goldfish-critic` returns a severity-ordered numbered list (the human decides what
blocks); `goldfish-code-reviewer` gives each finding `FIX` or `REBUT`;
`goldfish-diagnostician` returns root cause + minimal surface + a proposed test.

**D17 — One writer subagent for `bootstrap`.** Read-only Goldfish cannot write
READMEs; `egm-summarizer` (Write-capable) preserves the per-directory context
isolation that makes `bootstrap` worth doing.

**D18 — Confirmation lifetime = per command *version*, not per invocation.**
`confirmed` is keyed by `sha256(command)` in a persisted, git-ignored file, so a
confirmed command stays confirmed until its text changes; editing `.egm/config`
re-prompts, re-running `/egm:build` does not. An earlier draft said "per
invocation", which the schema contradicted — a reviewer caught the two claims
disagreeing. This is the weaker but honest reading: the gate exists so a human sees
a committed, executable string *once*, not to re-ask on every run.

**D19 — `build` runs in a FRESH session, not the Elephant's.** When `design`
approves a doc it stops and tells the human to run `/egm:build` in a new session;
`design` never builds. Reasons, in order of weight: (1) it is the framework's own
thesis — `sizeof(docs) << sizeof(code)` means the *document* carries intent, so if
the builder needs the design conversation the doc failed the comprehension test it
just passed; (2) it bounds context — the Elephant holds discovery, argument,
drafts and every reviewer verdict, and stacking a 14-step build on top is exactly
the context-exhaustion failure the critic identified; (3) it matches the article's
Phase 4, which hands the finalized doc over rather than continuing. Cost: the
human opens a new session — cheap, and cross-session resume already works
(`status: building` + `.egm/state.json`), so a long build can span sessions too.

**D20 — `build` and `fix` maintain the README index they consume.**
`bootstrap` generates the README hierarchy, and `design` Phase 1a discovers context
*through* it — so every build that adds or removes files silently invalidates the
index the next design will rely on, and `drift` cannot notice because it checks
existence, not accuracy (D13). Left alone, the framework rots its own context layer
a little with each feature it ships. So: **when a README hierarchy exists, a step
that changes a directory's file set or purpose must update that directory's
`README.md` in the same commit**, where the code reviewer sees it in the diff.
This is an explicit exception to "touch only the step's declared files" — carve it
out rather than let the rule silently forbid the maintenance. Scope is deliberately
narrow: only directories the step actually touched, no cascading. Parent rollups
can still drift; refreshing those stays a `/egm:bootstrap <dir>` job, and README
accuracy remains unverified either way.

---

## Section 3 — Implementation Plan (PR-sized steps)

Per `core/document-schema.md`, each step's `Files:` entry names files as backticked
`path` tokens that `drift` extracts.

**Step 1 — Plugin skeleton (PR).** ✅ done
Files: `.claude-plugin/plugin.json`, `.claude-plugin/marketplace.json`, `LICENSE`,
`README.md` (stub, finalized Step 14).
*Verify:* `/plugin marketplace add ./` + `/plugin install egm` (**C4 resolved**).

**Step 2 — Core specs (PR).** ✅ done (updated by this revision)
Files: `core/methodology.md`, `core/document-schema.md`, `core/config-schema.md`,
`core/change-template.md`, `snippets/claude-md.md`.
*Verify:* a readiness reviewer parses this design against `document-schema.md`
(pre-Step-3 this was a generic stand-in, per D15).

**Step 3 — Goldfish subagents (PR).** ✅ done
Files: `agents/goldfish-comprehension.md`, `agents/goldfish-critic.md`,
`agents/goldfish-readiness.md`, `agents/goldfish-code-reviewer.md`,
`agents/goldfish-diagnostician.md`.
*Verify:* dispatchable as `subagent_type` (**C2 resolved**: namespaced
`egm:goldfish-*`). **GATE: real Goldfish re-review this doc before Step 4+.** ✅ done

**Step 4 ✅ — Scripts pt.1 (PR).**
Files: `scripts/egm-branch.sh`, `scripts/egm-verify.sh`.
*Verify:* shell tests — `ensure` creates `egm/<feature>` from `merge-base(trunk,
HEAD)` and exits 2 on a dirty tree; `check` exits 1 on a foreign `EGM-Feature`;
`verify run` exits 3 with the command on stdout when unconfirmed, 0 after
`confirm`, 4 on a missing key.

**Step 5 ✅ — Scripts pt.2 (PR).**
Files: `scripts/egm-diff.sh`, `scripts/egm-cap.sh`.
*Verify:* `diff write` includes a newly-created file and leaves the index clean;
`treehash` changes when the worktree changes; `cap inc` persists across
invocations and exits 1 at the limit.

**Step 6 ✅ — `init` (PR).**
Files: `commands/init.md`.
*Verify:* JS + Python samples produce the expected `.egm/config` (incl. `trunk`)
and the three ignore entries.

**Step 7 ✅ — No-Code hook (PR).**
Files: `hooks/hooks.json`, `hooks/no_code_guard.sh`.
*Verify:* a `Write`/`NotebookEdit` to source is blocked while armed; `docs/` and
`.egm/review/` pass; **writes to `.egm/active` and `.egm/state.json` are denied even
when unarmed**; a different branch passes (**C3**: exit-2 vs JSON, stdin fields).

**Step 8 ✅ — `design` (PR, one file, one PR).**
Files: `commands/design.md`.
*Verify:* end-to-end on a toy feature — discovery with and without READMEs, the
hook blocks mid-Phase-1, verdicts land in `.egm/review/`, the cap escalates and
`--override` is required, approval commits the doc (**C1**).

**Step 9 ✅ — `build` (PR).**
Files: `commands/build.md`.
*Verify:* one commit per step; a tree modified after review is refused; a missing
config key halts; exit-3 triggers a confirmation gate.

**Step 10 ✅ — `fix` (PR).**
Files: `commands/fix.md`.
*Verify:* proposed test is RED before and GREEN after.

**Step 11 ✅ — `drift` (PR).**
Files: `commands/drift.md` (report-only), `scripts/egm-manifest.sh` (deterministic
manifest extraction + frontmatter reads, so the parse is tested rather than
eyeballed by the model).
*Verify:* detects a seeded missing/extra file within manifest directories; writes
nothing; extraction round-trips this repo's own design doc and one authored by a
different session.

**Step 12 ✅ — `bootstrap` + summarizer (PR).**
Files: `commands/bootstrap.md`, `agents/egm-summarizer.md`.
*Verify:* a sample subtree yields leaf READMEs and rollups that list their covered
leaf paths; re-running regenerates.

**Step 13 ✅ — Tests / fixtures (PR).**
Files: `tests/fixtures/gap-sample.md`, `tests/run.md`, `tests/scripts/run-tests.sh`.
*Verify:* the script harness runs the Step-4/5 shell tests and reports pass/fail;
the fixture draws `NOT READY`.

**Step 14 ✅ — README finalize + self-review (PR).**
Files: `README.md`.
*Verify:* the three Goldfish on this doc are clean/triaged; `docs/designs/egm.md`
→ `status: done`.

### Build order
1–3 done (gate passed → this revision). 4–5 (scripts) before 9–10. 6 before 9.
7 before 8. 8 before 9. 11–12 after foundations. 13–14 last.

### Known limitations (accepted for v1)
- **Shell bypass:** `Bash` is unmatched, so a determined model can write source or
  remove the marker. The guard targets accidents.
- **Helpers are not enforced:** skipping a script defeats its check (D5).
- **Session context:** largely designed out by D19 — `build` starts fresh from the
  doc instead of inheriting the design conversation. A very long build can still
  fill its own session; `status: building` plus `.egm/state.json` let it resume in
  another one, and the doc plus `.egm/review/` remain the durable record of *why*.
- **`fix` caps are per-invocation**; `.egm/state.json` is git-ignored.
- **README accuracy is unverified**; `drift` checks existence, not correctness.

### Implementation-time confirmations
- **C1 — ✅ resolved.** Plugin commands surface namespaced as `/egm:<name>`
  (`/egm:init`, `/egm:design` both dispatched). Verified end-to-end on a trial
  repo: discovery found the relevant modules unprompted, source writes were
  refused mid-design, three reviewer verdicts landed in `.egm/review/` across two
  rounds, and approval flipped `status: approved`, disarmed the marker, and
  committed with a contiguous `EGM-Feature`/`EGM-Step: 0` trailer block that
  git's own `%(trailers)` parser accepts. Nothing was pushed.
- **C2 — ✅ resolved:** plugin agents dispatch as `egm:<name>`.
- **C3 — ✅ resolved (live, post-restart).** `PreToolUse` blocks on **exit 2** and
  surfaces the guard's stderr to the model verbatim. Confirmed in a running
  session: a `Write` to `scripts/probe.sh` while armed was **refused**; a `Write`
  under `docs/` was **allowed**; and a `Write` to `.egm/active` — the model
  attempting to disarm the guard — was **refused**. Caveat learned the hard way:
  **hooks register at session start**, so `/plugin install` alone leaves the guard
  inactive until a restart (documented in the README).
- **C4 — ✅ resolved:** marketplace source `./` works.
- **C5 — ✅ resolved.** `${CLAUDE_PLUGIN_ROOT}` is expanded in `hooks.json`; the
  guard ran from the installed plugin path against the *target* repo's cwd. The
  same form is therefore safe for `commands/*` to invoke `scripts/egm-*.sh`.
