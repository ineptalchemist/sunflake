# sunflake

A dendritic NixOS configuration: `flake-parts` composes the flake outputs and
`import-tree` auto-imports every `.nix` file under `modules/`. Adding a file adds
a module.

## Where things are

- `README.md` — the human view: layout, layers, the first-install sequence, and
  the Deferred list (what is deliberately absent, and why).
- `docs/install.md` — the install runbook: pre-flight, the installer ISO,
  disko, `nixos-install`, first boot and the post-install checks.
  `docs/partitioning.md` is the storage and agent-workspace reference.
- `modules/installer/` — `nixosConfigurations.installer` and
  `packages.installerIso`: the minimal ISO carrying `/iso/sunflake` and the five
  private inputs. It is not a host.
- `rigup.toml` — the host agent's rig: it extends `nixos-rig` from the
  `ricebuddy` input, which owns the NixOS riglets (`sunflake-architecture` for
  the declaration model, `sunflake-conventions` for this tree's rules and the
  check loop, `sunflake-install` for the install sequence) and the harness. The
  buddy rigs live in their own repos (`ricebuddy`, `codebuddy`, `notebuddy`,
  `rootbuddy`); read them before changing anything.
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
- **`nixos-install` builds with `--store /mnt`**, not the live RAM store: the
  stick carries sources, not the target closure, and the install needs network
  for cache.nixos.org.

## Ground rules

- **Only `portable` has booted, and it now runs the btrfs/disko layout**
  (reinstalled 2026-10-26 from the minimal ISO: plain systemd-boot, no
  Lanzaboote). `tower` and `server` are still build-only (the placeholder
  hardware configs), so treat their runtime behaviour as unverified — and
  prefer checking the running machine to reasoning. `docs/install.md` is the
  reinstall runbook.
- **No secrets in this repository.** It is private, but it ships no credentials —
  including no account password, which is set on the machine at install time.
- **The GitHub token is a secret.** Keep it in the account's 0600
  `~/.config/nix/nix.conf` (or root's), never `/etc/nix/nix.conf`: that file is
  world-readable, the `buddy` uid can read it, and the token grants GitHub
  write.
