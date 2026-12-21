# Vision: sunflake as an agent-managed NixOS

Status: agreed 2026-12-16. This note is the product frame for the GitHub
milestones; the day-to-day design notes stay in the other files here.

## Thesis

sunflake is an agent-managed NixOS distribution: the Nix stays behind the
shell. A person asks their agent for something ("add Blender", "use a
different desktop shell", "update the system"), the agent edits the declarative
tree and verifies it, and the system tells the person in plain language that a
change is ready — one action applies it, one action undoes it. Installing is
boot the ISO, answer a few TUI screens, land at the desktop. Nobody has to
type `nixos-rebuild`, read a Nix trace, or know what a flake lock is.

## Decisions (2026-12-16)

- **Public**: everything will be public eventually; the repository may move
  first. The default install path must not need private inputs or a GitHub
  token.
- **Audience**: non-technical first; a terminal stays as a fallback. A more
  conventional desktop shell will be planned as an option alongside
  Hyprland/Caelestia.
- **Apply UX**: decided per feature — whichever of a CLI command, desktop
  notification, bar indicator or GUI window fits that feature.
- **Updates**: stable, tested snapshots by default; the mechanics stay pinned
  (`flake.lock` is the source of truth) and updates are offered on a schedule;
  auto-update is opt-in. A rolling channel can exist as a choice.
- **Order**: M1 first (on `portable` today). The rest of M2 — including
  installing on a tower — is revisited once M1 is running.

## End-state user journey

1. **Install** — boot the ISO, answer the screens (disk, LUKS, passwords,
   optional agent), land at a login prompt.
2. **Use** — a normal Hyprland/Caelestia desktop; the agent is available;
   `sunflake status` says healthy, nothing pending.
3. **Change** — ask the agent; it edits, runs the checks (and a VM boot smoke
   test for system/desktop changes), commits locally; the shell says the change
   is ready.
4. **Apply** — one action applies, health-checks, and says "reboot needed" or
   done. Failure or a bad boot leaves the previous generation one action away.
5. **Update** — `sunflake update` or a scheduled check offers the next tested
   snapshot through the same loop — no new concepts.

## Friction to remove

- `rebuild` exists but is terminal-only, has no pending-change concept, no
  diff/preview, no health check, no undo story.
- Verification is developer-facing: `nix fmt`, `nix flake check` (which skips
  home configs), manual builds; VM testing only exists for the installer;
  sandboxed agents cannot see the live machine.
- Nix internals leak: flake locks, generations, pins, GC roots, home vs system,
  the tracked-tree trap, hardware configs, private-input tokens.
- Installer v3 is tower-only and needs private inputs at `/iso/repos/*`;
  `portable` is excluded by the sops key step.
- Customization is a tree-structure puzzle: no feature catalog, no ownership
  guidance at request time, no onboarding.

## Update model

An update is: move some pins in `flake.lock` → rebuild → new generation →
optionally reboot → rollback is the previous generation.

- **Explicitly pinned** (today): deterministic, one commit per update, easy
  rollback — but security updates wait until someone runs an update, and a
  non-technical user will not.
- **Rolling latest**: fresh, but a moving target with no curation; too risky
  for the default without strong CI.
- **Curated snapshots** (chosen): the distro publishes immutable, tested
  snapshots — a particular `flake.lock` (and matching code) that passed
  `nix flake check`, home builds and a VM boot smoke test. Machines track a
  channel (`stable`: snapshots that soaked for a few days; `rolling`: newest
  green snapshot). `sunflake update` moves the machine from snapshot N to N+1,
  verifies locally through the same apply loop, and offers apply/reboot with
  rollback. Lineage is the stable NixOS release branch by default. A scheduled
  check notifies "update ready"; auto-update is opt-in.

## Milestones

Each milestone is an outcome with a success criterion. The GitHub milestone
has the same name.

### M1: Apply with confidence

Outcome: the agent → user change loop works on a running machine.

- `sunflake` CLI: `status`, `diff`, `verify`, `apply`, `rollback`, with
  plain-language output and a JSON mode for agents.
- Pending-change state: what is applied, what is pending (commits since apply,
  plus dirty tree), verification result, generation ids.
- Verification gate: format check, `nix flake check`, build affected host and
  home configs, and a host VM boot smoke test for system/desktop changes.
- Shell signal: notification when a verified change is ready, one-action apply.
- Rollback: one command returns system and home to the last good generation.
- Agent rig knows the contract (verify; never apply unasked).

Success: a non-technical user can request a change, apply it with one action,
and undo it if it went wrong — with no Nix trace.

### M2: Install anywhere

Outcome: a stranger installs sunflake on a clean UEFI machine without typing a
shell command and without a GitHub token.

- Generic install path: any UEFI machine, disk picker, standard layout,
  optional LUKS, generated hardware config.
- Default build/install needs no private inputs or token (agent stack public
  or opt-in).
- First boot: account, optional agent enablement, welcome/status.
- Includes the installer v3 slice (now in `ineptalchemist/sunflake-installer`).

Success: KVM end-to-end install on a generic host plus one real clean-machine
install.

### M3: Stay current

Outcome: the machine stays patched without the user knowing what a flake lock
is.

- Release snapshots pipeline: tested lock sets published as stable/rolling
  channels.
- `sunflake update`: move to the next snapshot through the M1 loop.
- Scheduled check + "update ready" notification; opt-in auto-update.
- `sunflake doctor`: SMART, disk, boot space, GC roots, failed units,
  generations/pins, update freshness — explained.
- Auto-rollback if a new generation fails to boot or the session never comes up.

Success: an installed machine stays current unattended for a month and
recovers from a bad update with one action.

### M4: Make it yours

Outcome: features and settings are named, discoverable capabilities for the
agent and the user.

- Feature catalog: `sunflake.features.<name>` with description, eligibility,
  and agent-facing guidance; `sunflake features list/enable/disable`.
- Ownership rules in the catalog (Nix-owned vs runtime GUI settings).
- Conventional desktop shell option (e.g. KDE Plasma or GNOME), as a third
  `sunflake.shell` choice alongside Caelestia/DMS.
- First-login onboarding and discoverability.
- Package/app request workflow for the agent (nixpkgs vs flatpak vs catalog).

Success: a new user asks for a capability by name and gets it without
conflicting configuration.

### M5: Public release

Outcome: sunflake is a distributable, versioned project.

- Public component surface (buddybox and the rigs published or clearly
  optional), with licences and docs.
- Versioned releases: tag, ISO artifact, changelog; CI builds and VM-tests on
  PRs.
- Public docs: install guide, user-facing docs, contributing guide, issue
  templates.

Success: a stranger goes from the repo or ISO page to a running desktop, and
can report a bug usefully.
