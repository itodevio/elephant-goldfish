# The Elephant-Goldfish Model (EGM)

Distilled from Dave Rensin, *"Elephants, Goldfish, and the New Golden Age of
Software Engineering"*:
https://drensin.medium.com/elephants-goldfish-and-the-new-golden-age-of-software-engineering-c33641a48874

This file is the plugin's canonical statement of the method, so nothing in EGM
depends on fetching the external article.

## The core idea

Generative AI writes code faster than humans can *design* it. If the reasoning
behind a change lives only in a throwaway chat, it evaporates and technical debt
auto-scales. EGM makes a **human-reviewed design document** the authoritative
artifact — code is generated *from* it, not the other way around.

Governing axiom: **`sizeof(docs) << sizeof(code)`**. It is cheaper, faster, and
more reliable to give an AI intent through a concise design doc than to make it
re-read tens of thousands of lines of source.

## The two animals

- **The Elephant** — a context-rich, persistent session that "never forgets." It
  holds the whole design conversation, the arguments, the tradeoffs, and produces
  the design document.
- **The Goldfish** — a brand-new session with *zero* memory. It knows only what is
  put directly in front of it. Its job is to prove the design document is
  self-contained. You **feed the Elephant; test it against the Goldfish.** One
  Elephant, many Goldfish.
- **The Human** — the executive. Retains final authority over intent and
  architecture. The AI is a partner, never an autonomous decision-maker.

## The nine steps (the article's method)

**Phase 1 — Grow the Elephant (NO CODE)**
1. **Context loading** — feed existing docs/code; make the AI restate its
   understanding and correct it.
2. **The "No-Code" rule** — a 20–30 minute design discussion; code generation is
   forbidden.
3. **The sycophant challenge** — force the AI out of agreement mode: *"Your
   highest and best use is to challenge my thinking."*
4. **First-draft technical proposal** — the AI proposes an approach in
   prose/pseudocode; argue until it settles.

**Phase 2 — Teach the Elephant** — write the design doc: (0) the problem, (1) the
technical plan, (2) alternatives rejected, (3) every file enumerated with
rationale.

**Phase 3 — The Goldfish protocol (fresh sessions)**
5. **Comprehension test** — a blank session explains the system from the doc alone.
6. **Critic review** — a blank session hunts gaps, edge cases, risks.
7. **Implementation readiness** — a blank session confirms zero ambiguity.

**Phase 4 — Implement**
8. **Coding with guardrails** — hand over the finalized doc; demand strict adherence.
9. **Mean code review** — a harsh review of the resulting diff; iterate.

## How this plugin maps the method to Claude Code

- Elephant → the main session; Goldfish → read-only **subagents** with isolated
  context; Human → **`AskUserQuestion`** approval gates.
- Steps 1–4 → `/egm:design` Phase 1 (discover + adversarial discussion). Phase 2 →
  `/egm:design` drafting. Steps 5–7 → the three review Goldfish
  (`goldfish-comprehension`, `goldfish-critic`, `goldfish-readiness`). Steps 8–9 →
  `/egm:build` (implement per step + `goldfish-code-reviewer`).
- The "No-Code rule" is given teeth by a `PreToolUse` hook; the sycophant
  challenge is baked into the command/agent prompts.

EGM in this plugin is a faithful superset: it adds a mechanically-enforced
No-Code deterrent, small per-step commits, and the maintenance tools `fix`,
`drift`, and `bootstrap`. What it can enforce structurally vs. what remains a
prompt-level discipline is stated honestly in `docs/designs/egm.md`.
