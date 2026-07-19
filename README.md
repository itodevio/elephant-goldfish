<!-- STUB — finalized in Step 14 of docs/designs/egm.md. -->

# EGM — Elephant-Goldfish Model for Claude Code

Spec-driven development as a Claude Code plugin. One context-rich **Elephant**
session authors a design document; fresh, isolated, read-only **Goldfish**
subagents stress-test whether it stands on its own **before any code is written**.

> 🚧 **Under construction.** This plugin is being built from its own approved
> design spec. The authoritative reference is
> [`docs/designs/egm.md`](docs/designs/egm.md).

## Commands (v1)

| Command | Purpose |
| :--- | :--- |
| `/egm:init` | Capture the project's real test/lint/build commands into `.egm/config`. |
| `/egm:design <feature>` | Discover context → adversarial discussion → draft → isolated Goldfish review → approved design doc (no code). |
| `/egm:build <feature>` | Implement the approved plan as small, individually-reviewed per-step commits. |
| `/egm:fix <bug>` | Lightweight bug flow: isolated diagnosis → failing-test-first → minimal fix → isolated review. |
| `/egm:drift [feature]` | Report design-vs-code file divergence. |
| `/egm:bootstrap <dir>` | Compress a subtree into a reviewable README hierarchy. |

## Install

```
/plugin marketplace add ./     # from the repo root (or an absolute path to it)
/plugin install egm
```

Then **restart Claude Code**. Commands and agents are picked up on install, but
**hooks are registered at session start** — so the No-Code guard is not active
until you start a new session. (The plugin is copied into
`~/.claude/plugins/cache/…` and pinned to a commit, so re-run `/plugin install`
after changing the plugin, then restart again.)

## License

MIT — see [LICENSE](LICENSE).
