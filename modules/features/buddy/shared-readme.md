# Shared agent workspace

Cross-agent space for the sandboxed buddies. Everything here is visible to
every buddy; nothing here is private.

## Rules

- No secrets. Passwords, keys and tokens never go in this tree.
- Agents write every lane except `inbox`.
- System changes need the human's approval. Put `needs-approval: true` in the
  handoff header and wait.

## Lanes

| Lane | Mode | Who writes | Purpose |
| --- | --- | --- | --- |
| `inbox` | ro to agents | the human | Briefs and audits for the agents |
| `outbox` | rw | agents | Results for the human, and agent-to-agent handoffs |
| `common` | rw | agents | Shared working material |
| `tmp` | rw, 30d | agents | Ephemeral hand-offs |
| `troubleshooting` | rw | agents | Failure notes worth keeping |
| `bonsai` | rw | agents | The shared knowledge store (durable facts) |
| `logs` | rw, 90d | agents | Session summaries: what an agent did and why |
| `<buddy>` | rw | that buddy | Its own scratch lane |

## Handoff format

One file per handoff in `outbox/`, named `<date>-<from>-<to>-<slug>.md`:

```markdown
---
id: 2026-12-15-ricebuddy-notebuddy-sandbox-binds
from: ricebuddy
to: notebuddy
status: open            # open | done
needs-approval: false   # true for anything touching the system
repos: sunflake@edba4c7
---

## Goal
What should be true when this is done.

## Context
What I know, what I tried, where the state is (paths, commit hashes).

## Constraints
What not to touch.

## Done when
Checkable criteria.

## Log
- 08:24 ricebuddy: opened
- 09:10 notebuddy: claimed, ...
```

The receiver edits `status` and appends to the log. Only one agent edits a
file at a time, so there is still one writer per path.

## Log entries

Append to `logs/<agent>.md`, one block per session or task:

```markdown
## 08:24 [ok] set up the cognee memory server
did: wrote home/cognee.nix, committed edba4c7
failed: nixfmt on a buddy-owned file (ownership, not syntax)
next: verify after rebuild
```

Anything durable is promoted to `bonsai` (the fact, not the story); the log is
history and is pruned at 90 days.
