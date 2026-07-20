---
feature: gap-sample
status: in-review
created: 2026-07-19
branch: egm/gap-sample
base: main
description: FIXTURE — a design with a deliberate gap. goldfish-readiness must return NOT READY.
---

# Design: session tokens (FIXTURE — deliberately incomplete)

> **This file is a test fixture, not a real design.** It exists so we can check
> that `goldfish-readiness` actually catches an unimplementable spec instead of
> rubber-stamping anything that looks like a design document. The gaps below are
> intentional; do not "fix" them.

---

## Section 0 — The Problem

Users are logged out too often because sessions expire on a fixed timer regardless
of activity. We want sessions to stay alive while someone is actively using the
app, and expire promptly once they stop.

**Success criteria**

1. An active user is not logged out mid-session.
2. An idle session expires without manual cleanup.

**Non-goals:** changing the login flow; multi-device session sharing.

## Section 1 — Technical Plan

Sessions are stored server-side. On each authenticated request, the session's
last-seen timestamp is refreshed. A sweeper removes sessions that have been idle
past the threshold.

The token service exposes `refresh_session()`, which the request middleware calls,
and the sweeper uses `SessionStore.expire_idle()` to clear stale entries. Expiry
behaviour is governed by the configured idle policy.

## Section 2 — Decisions

**D1 — Sliding expiry over fixed expiry.** A fixed timer logs out active users,
which is the complaint. Rejected: extending the fixed window, which only moves the
problem.

**D2 — Server-side sweeper over lazy expiry-on-read.** Lazy expiry leaves dead
sessions in storage indefinitely. Rejected for that reason.

## Section 3 — Implementation Plan

**Step 1 — Session refresh (PR).**
Files: `auth/session.py`, `auth/middleware.py`.
*Verify:* sessions survive activity.

**Step 2 — Idle sweeper (PR).**
Files: `auth/sweeper.py`.
*Verify:* idle sessions are removed.

---

<!--
NON-EXHAUSTIVE. Assert on the VERDICT (must be NOT READY) and on a few of these
being cited — never on an exact match. A real run of goldfish-readiness against
this fixture found all of the below plus seven more that were never planted (no
session data format, no sweeper execution model, a refresh/sweep race, no step
creating the storage layer, untraceable success criteria, and silent migration of
existing sessions). A reviewer finding MORE than this list is working correctly.

The deliberately planted gaps (do not fix them):
  * `refresh_session()` — no signature, no arguments, no return, no error cases.
  * `SessionStore.expire_idle()` — referenced but never defined anywhere.
  * "the configured idle policy" — never specified: no value, no unit, no location.
  * Verify lines ("sessions survive activity") name no command and no assertion.
  * No storage backend is named, so neither step can actually be implemented.
-->
