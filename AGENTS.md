# sunflake

A dendritic NixOS configuration: `flake-parts` composes the flake outputs and
`import-tree` auto-imports every `.nix` file under `modules/`. Adding a file adds
a module.

## Where things are

- `README.md` — the human view: layout, layers, the first-install sequence, and
  the Deferred list (what is deliberately absent, and why).
- `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md` — contribution
  workflow and checks, private vulnerability reporting (never a public issue),
  and community expectations.
- `docs/install.md` — the install runbook: pre-flight, the installer ISO,
  disko, `nixos-install`, first boot and the post-install checks.
  `docs/partitioning.md` is the storage and agent-workspace reference.
- `modules/installer/` — `nixosConfigurations.installer` and the **top-level**
  `installerIso` output (not under `packages`: that recurses into every host).
  The minimal ISO carries `/iso/sunflake`, the five flake inputs and
  `sunflake-install`, a Go program (`modules/installer/src/`) with two layers:
  a terminal UI and a prompt-free engine (`sunflake-install run --answers …`).
  The installer is not a host. Its host table is `flake.installer`, its disko
  wrapper is `_disko-wrapper.nix`, and `modules/checks/installer` asserts both.
  The design is `plan/sunflake-installer-v4-plan.md`, building on
  `plan/sunflake-installer-v3-plan.md` (engine and v3 TUI).
- `rigup.toml` — the host agent's rig: it extends `nixos-rig` from the
  `ricebuddy` input, which owns the NixOS riglets (`sunflake-architecture` for
  the declaration model, `sunflake-conventions` for this tree's rules and the
  check loop, `sunflake-install` for the install sequence) and the harness. The
  buddy rigs live in their own repos (`ricebuddy`, `codebuddy`, `notebuddy`,
  `rootbuddy`); sunflake consumes their `rigs` outputs but does not own their
  internals — see [Repository boundaries](#repository-boundaries).
- `home/hypr/` + `home/hypr-vars.lua` / `home/hypr-user.lua` — the compositor's
  Lua config and its overrides. `~/.config/hypr/` belongs to Home Manager except
  `scheme/current.lua`, which the caelestia CLI rewrites at runtime; the
  `sunflake-conventions` riglet has the ownership table and says where a change
  belongs.
- `home/caelestia.nix` — the Caelestia shell's settings
  (`programs.caelestia.settings` → `~/.config/caelestia/shell.json`) and its
  screen-edge band. It also carries `programs.caelestia.cli.settings` — the
  CLI's `theme` toggles, which drive the terminal palette, btop, fuzzel and the
  GTK/Qt colours (the `sunflake-conventions` riglet has the ownership table).
  The `sunflake-hyprland` riglet says which parts of the desktop the shell
  draws and which belong to Hyprland.
- `plan/` — working notes from earlier sessions, indexed by `plan/README.md`.
  They carry the status of unfinished work (the buddy slices, the shell
  selector, the app wheel) and the diagnoses behind fixes already in the tree.
  `docs/` is the reference layer (`partitioning.md`, `srt.md`).
- `wallpapers/` + `home/wallpapers.nix` — the image set, installed into
  `~/Pictures/Wallpapers` where Caelestia scans. The files are in Git so a
  reinstall does not depend on a copy in someone's Pictures directory.
- `modules/features/buddy/` — the shared `buddy` account, the `/srv/buddy`
  workspace (tmpfiles + group ACLs), and the three human-facing launchers.
- `modules/features/ricebuddy/` — the three sandboxed buddies' inner
  `<name>-sandbox` launchers, built with `buddybox.lib.mkSandbox` from each rig
  input (`ricebuddy`, `codebuddy`, `notebuddy`). The bwrap argv, the init stage
  and the argv check live in buddybox, not here.
- `modules/features/rootbuddy/` — the user-space break-glass `rootbuddy`
  command: `/home` and `/srv` snapshots, a resource-limited system scope with a
  default-deny egress filter and a loopback allowlisting proxy, and a zenity
  sudo askpass. It runs as `user`, outside the buddybox sandbox; there is no
  separate rootbuddy account.

## Repository boundaries

One write domain per session. `ricebuddy` gets three checkouts — `sunflake`,
its own `ricebuddy` rig, and `buddybox`. Every other buddy gets one. The host
agent and the sandboxed ricebuddy are the same domain, so both use that set; no
agent gets another buddy's rig. Reading a rig's flake output to integrate it is
fine; vendoring its instructions or tools is not.

- **`sunflake` owns the host.** This repo owns the host-side wiring —
  `modules/_buddies.nix`, `modules/features/buddy`, `modules/features/ricebuddy`,
  the flake inputs and lock, the install/storage docs, and the launcher checks.
  This agent writes here.
- **Each buddy owns its rig.** `ricebuddy`, `codebuddy`, `notebuddy` and
  `rootbuddy` own their `AGENTS.md`, README, riglets, tools, entrypoint and
  domain checks. A change to one is made in a session checked out on that repo,
  under that repo's rules. That keeps each rig light: it carries only its own
  context and tools, and improves itself there. The host agent may work in
  `repositories/ricebuddy` because that is its own rig; changing it affects both
  the host agent and the sandboxed ricebuddy, so verify both. `codebuddy`,
  `notebuddy` and `rootbuddy` are not mounted here.
- **`buddybox` is shared infrastructure, and a ricebuddy write domain.** It
  supplies the sandbox argv, init stage and argv checks to every rig, so a
  change there reaches every buddy — verify all launcher checks before handing
  it off. It is mounted read-write in the ricebuddy sandbox alongside `sunflake`
  and `ricebuddy`.
- **The contract is small.** A rig exposes
  `rigs.<system>.<name>-rig` with `entrypoint` and `toolRoot`. Sunflake supplies
  `stateDir`, `defaultRepo`, `servicePort`, `gitIdentity`, `extraBinds` and the
  check. Keep that interface stable; do not pull rig internals into this repo.
- **Cross-agent data is not source sharing.** Use
  `/srv/buddy/shared/{inbox,outbox,common,tmp,troubleshooting}` for hand-offs.
  Do not add another buddy's `work/` or `home/` to a sandbox bind, and do not
  add another rig's tools to the host agent's PATH.
- **Cross-repo changes are separate reviews.** If a change needs sunflake and a
  rig, update the contract here and make the rig change in its own session;
  merge and test them as two changes, not one sprawling branch.

## Traps that do not error

- **A file under `modules/` must be a flake-parts module**, or carry a `_` prefix
  so import-tree skips it. A plain NixOS module imported as flake-parts takes
  every host down on infinite recursion.
- **A flake in a git working tree is read as the tracked tree**, so an unstaged
  file is invisible: `nix eval` and rebuilds quietly use the old tree. `git add`
  first, then evaluate.
- **`programs.git` in a home config makes `~/.config/git/config` a store
  symlink**, so `gh auth setup-git` and `git config --global` fail with
  "Read-only file system". System-wide pager settings live in
  `modules/features/git/` (`/etc/gitconfig`); the user layer (`~/.gitconfig`)
  must stay writable and out of Nix.
- **`home.sessionVariables` only reaches login shells.** Anything a GUI app or a
  session service must see — Qt plugin paths, portal environment — goes in
  `systemd.user.sessionVariables`, which writes `environment.d`.
- **The installer ISO embeds `self.outPath`**, so its payload is the *tracked*
  tree: `git add -A` (or commit) before `nix build .#installerIso`, or an
  untracked file is silently missing from `/iso/sunflake`. The ISO is read-only,
  so `nixos-install` needs `--no-write-lock-file`.
- **The sops host key is not in the repo or the ISO.** On `portable`, activation
  reads `/var/lib/sops-nix/key.txt` before accounts are created; a reinstall
  that does not restore it from the offline backup fails at user setup.
- **`nixos-install` builds with `--store /mnt`**, not the live RAM store: the
  stick carries sources, not the target closure, and the install needs network
  for cache.nixos.org.

## Ground rules

- **Only `portable` has booted, and it now runs the btrfs/disko layout**
  (reinstalled 2026-10-26 from the minimal ISO: plain systemd-boot, no
  Lanzaboote). `tower-amd`, `tower-nvidia` and `server` are still build-only
  (the placeholder hardware configs), so treat their runtime behaviour as
  unverified — and prefer checking the running machine to reasoning. `docs/install.md` is the
  reinstall runbook.
- **No plaintext secrets in this repository.** It is public, so it must never
  contain secrets. `portable`'s account password hashes are sops-encrypted in
  `secrets/portable.yaml`; the host age key is on root at
  `/var/lib/sops-nix/key.txt` and the admin key is outside the repo. Never commit
  either private key.
- **The GitHub token is a secret.** Keep it in the account's 0600
  `~/.config/nix/nix.conf` (or root's), never `/etc/nix/nix.conf`: that file is
  world-readable, the `buddy` uid can read it, and the token grants GitHub
  write.
