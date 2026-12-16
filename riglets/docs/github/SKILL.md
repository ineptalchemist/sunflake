---
name: github
description: Read and act on GitHub from the host agent (gh): issues, PRs, the project board, with the human's own authenticated session.
---

# GitHub from the host agent

`gh` is on the host PATH and authenticated as the human (`gh auth status`).
Unlike the sandboxes, the host agent can use that session to read and write.

## The project

- `ineptalchemist/BONSAI` is the bonsai project: issues #3-#15, labels
  `area/*`/`type/*`, milestones `Beta` (due 2027-01-16), `Approval UX`,
  `Substrate hardening`.
- The board is user project #1 "Bonsai":
  `gh project item-list 1 --owner ineptalchemist --format json`, fields
  Status, Priority, Size.
- Issue types are org-only, so hierarchy is sub-issues (`--parent N`).

## Working with it

```sh
gh issue list -R ineptalchemist/BONSAI --state open
gh issue create -R ineptalchemist/BONSAI --title ... --body ... --label area/substrate
gh project item-add 1 --owner ineptalchemist --url <issue url>
gh pr list -R ineptalchemist/BONSAI
```

Conventions: agents commit locally and the human pushes and opens PRs. A PR
body references its issue (`Closes #N`). Labels say where and what kind, the
milestone says when, the board fields say how urgent and how big.

## Care

Writes to the shared project (labels, milestones, project fields, issues) are
visible to everyone. Do them only when the task asks, and report what changed.
