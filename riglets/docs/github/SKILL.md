---
name: github
description: Read and act on GitHub from the host agent (gh): issues, PRs, the project boards, with the human's own authenticated session.
---

# GitHub from the host agent

`gh` is on the host PATH and authenticated as the human (`gh auth status`,
scopes include `repo`, `workflow`, `project`). Unlike the sandboxes, the host
agent can use that session to read and write.

## The projects

Two public repos and their user project boards, both under `ineptalchemist`:

- **`ineptalchemist/BONSAI`** (the knowledge store): board is user project #1
  "Bonsai"; labels `area/{substrate,approval-ux,multi-user,mcp,viewer,docs}` +
  `type/{bug,design,enhancement,chore}`; milestones `Beta` (due 2027-01-16),
  `Approval UX`, `Substrate hardening`.
- **`ineptalchemist/sunflake`** (this host configuration): board is user
  project #2 "sunflake"; labels `area/{desktop,rig,workspace,docs}` +
  `type/{bug,design,enhancement,chore}`; milestones are the product ladder
  from `plan/vision.md`: `M1: Apply with confidence`, `M2: Install anywhere`,
  `M3: Stay current`, `M4: Make it yours`, `M5: Public release`. Design notes
  live in `plan/*.md` and the issues link to them; `plan/README.md` is the
  index. The installer is its own repo now (`ineptalchemist/sunflake-installer`):
  installer bugs, features and design notes belong there, not on this board.

Both boards share the fields Status (Todo / In Progress / Done), Priority
(P0-now / P1-next / P2-later), Size (S / M / L / XL). Issue types are org-only,
so hierarchy is sub-issues (`gh issue create --parent N`).

## Working with them

```sh
gh issue list -R ineptalchemist/sunflake --state open
gh issue create -R ineptalchemist/sunflake --title ... --body ... \
  --label area/desktop --milestone "M2: Install anywhere" --parent N
gh project item-add 2 --owner ineptalchemist --url <issue url>
gh project item-edit 2 --owner ineptalchemist --url <issue url> \
  --field Priority --value P1-next
gh pr list -R ineptalchemist/sunflake
```

Conventions: agents commit locally and the human pushes and opens PRs. A PR
body references its issue (`Closes #N`). Labels say where and what kind, the
milestone says when, the board fields say how urgent and how big. GitHub issues
and the boards are the human backlog and roadmap; bonsai Trunks hold decisions
and state; `plan/*.md` notes are the design record (update the note's status
when an issue closes).

## Care

Writes to the shared projects (labels, milestones, project fields, issues) are
visible to everyone. Do them only when the task asks, and report what changed.
