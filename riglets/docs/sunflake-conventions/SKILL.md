---
name: sunflake-conventions
description: Work in the sunflake repository: the dendritic module tree, the check loop, and the traps that make an edit silently not apply.
---

# Working in sunflake

Sunflake is a dendritic NixOS configuration. [`flake-parts`](https://github.com/hercules-ci/flake-parts)
composes the flake outputs and [`import-tree`](https://github.com/denful/import-tree)
auto-imports every `.nix` file under `modules/` as a flake-parts module. Adding a
file adds a module — there is no import list.

## Before you change anything

**`git add` first, then evaluate.** The flake is read as the *tracked* tree, so a
new file that is not staged is invisible: evaluation and rebuilds quietly use the
old tree. This is the shape of nearly every trap here — nothing errors, the change
just does not happen.

The repository is normally at `~/projects/sunflake`. If it is not there, ask
rather than guessing.

## The tree

```
flake.nix / flake.lock     inputs, and the `import-tree ./modules` call
modules/
  systems.nix              which platforms flake-parts evaluates
  formatter.nix            what `nix fmt` runs
  home-manager.nix         instantiates home/ as flake.homeConfigurations
  system/<concern>/        the shared baseline, one concern per directory:
                           core (umbrella), boot, hardware, locale, network,
                           nix, graphics, audio, bluetooth, fonts, session, power
  attrs/<bundle>/          pure composition — imports only, never settings
  features/<app>/          one application plus the requirements it brings
  hosts/<host>/            default.nix (the flake output) + configuration.nix
home/                      standalone home-manager configs — NOT under modules/
riglets/                   this rig's riglets
```

Layers build on each other: `core` (any host boots) → `graphical` (adds GPU,
sound, bluetooth, fonts, session) → `power` (laptops) → `features/hyprland` →
`home/caelestia`. Nothing below knows about anything above.

## Four rules, and the failure each prevents

- **Everything under `modules/` must be a flake-parts module.** A plain NixOS
  module has to be wrapped: `flake.nixosModules.<name> = { ... }: { ... }`.
- **`home/` stays outside `modules/`** for the same reason — those files are
  home-manager modules, not flake-parts ones.
- **A `_` prefix means "not a module".** import-tree ignores any path containing
  `/_`. A plain NixOS module placed under `modules/` without one is imported as a
  flake-parts module, where `modulesPath` and `pkgs` do not exist, and *every host
  dies on infinite recursion*. `_hardware-configuration.nix` is the one example.
- **Give every module `key = "sunflake:<name>"`.** flake-parts drops duplicate
  modules that share a key; that is what makes it safe for bundles to import
  modules other bundles also import.

## The loop

```sh
nix fmt                 # nixfmt, via nixfmt-tree
nix fmt -- --ci         # non-zero if anything needs formatting
nix flake check         # evaluates every output
nix build .#nixosConfigurations.<host>.config.system.build.toplevel
```

That last one is the real test: it builds the system closure and runs NixOS's
`system.checks`. `statix` and `deadnix` are on PATH for linting.

**Prefer building to reasoning.** Every defect found in this repository so far — a
riglet that crashed on its first evaluation, a package attribute that does not
exist, a TOML array — was invisible to reading and obvious to the first build.

## Traps

- **`_hardware-configuration.nix` is a placeholder**, with invented device paths
  and empty kernel-module lists. It exists so the tree evaluates on a machine that
  is not the host, and **it will not boot**. Regenerate it on the machine
  (`nixos-generate-config --show-hardware-config`), stage the result, and note
  that it is also what supplies the initrd's `availableKernelModules` and the CPU
  microcode — neither is on by default.
- **`nix flake update` moves Caelestia and its Quickshell together.** Keep them in
  lockstep: drift between the shell and Quickshell is the failure mode that
  upstream warns about.
- **NixOS 26.05 specifics that have already bitten here:**
  - the NVIDIA option is `hardware.nvidia.modesetting.enable`, not `modeset`;
  - the font set is `nerd-fonts`, not `nerdfonts`;
  - `boot.supportedFilesystems` defaults to only `ext4` and `vfat`, and *nothing
    warns* when a declared filesystem is missing from it — the per-filesystem
    modules just stay off;
  - since xdg-desktop-portal 1.17 an explicit `xdg.portal.config` is required, or
    portals do nothing (nixpkgs does warn about this one).
- **Nothing in this repository has booted.** The hosts evaluate and build; treat
  all runtime behaviour as unverified.

## Changing things

- New **feature**: `modules/features/<app>/default.nix` exposing
  `self.nixosModules.<name>`, then import it from the hosts that want it.
- New **bundle**: `modules/attrs/<name>/default.nix`, imports only.
- New **host**: `modules/hosts/<host>/` with a `default.nix` (the
  `nixosConfigurations.<host>` output) and a `configuration.nix`, plus a
  `_hardware-configuration.nix`.
- **Install on a machine** is not just a rebuild: the repository's own
  documentation covers the first-install sequence, which is different from
  `nixos-rebuild`.
- **Secrets never go in this repository** — it ships no credentials, and neither
  does this rig. The account password is set on the machine at install time.
