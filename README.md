# sunflake

A dendritic NixOS configuration.

[`flake-parts`](https://github.com/hercules-ci/flake-parts) composes the flake
outputs and [`import-tree`](https://github.com/denful/import-tree) auto-imports
every `.nix` file under `modules/` as a flake-parts module. Adding a file adds a
module — there is no import list to keep in sync.

Started 2026-10-16 as a clean slate. It is an independent project: the earlier
`solflake` experiment is a separate directory and is not a dependency of, or
source for, this tree.

## Layout

```
flake.nix                     inputs + `import-tree ./modules`
modules/
  systems.nix                 which platforms flake-parts evaluates
  home-manager.nix            instantiates home/ as flake.homeConfigurations
  system/                     the shared baseline
    core/                     umbrella module every host imports
    boot/ hardware/ locale/ network/ nix/    thin seams, each overridable
  hosts/<host>/
    default.nix               the `flake.nixosConfigurations.<host>` output
    configuration.nix         host-specific NixOS module
    hardware-configuration.nix   generated on the machine (see below)
home/                         standalone home-manager configs (NOT under modules/)
  common.nix  tower.nix  portable.nix
```

Two conventions worth knowing:

- **`key`** — each module sets `key = "sunflake:<name>"`. flake-parts drops
  duplicate modules carrying the same key, which is what makes it safe for
  bundles to import each other.
- **`home/` stays out of `modules/`** — import-tree would treat anything under
  `modules/` as a flake-parts module, and home-manager configs are not that.

## Hosts

| host       | role     | notes                                                |
| ---------- | -------- | ---------------------------------------------------- |
| `tower`    | desktop  | NVIDIA RTX 3070 Ti, open kernel modules              |
| `portable` | laptop   | per-model quirks not chosen yet                      |
| `server`   | headless | no desktop modules, no home-manager configuration     |

All three assume UEFI (systemd-boot) and the `oca` account.

## First build

Nothing here has been evaluated yet — see **Status** below. On a Nix machine, per
host:

1. Generate and commit that machine's hardware config:
   ```sh
   sudo nixos-generate-config --show-hardware-config \
     > modules/hosts/<host>/hardware-configuration.nix
   ```
2. Create the lockfile (it is deliberately not committed — this box has no nix
   binary, so it cannot be produced here):
   ```sh
   nix flake lock
   ```
3. Check it evaluates, then switch:
   ```sh
   sudo nixos-rebuild dry-build --flake .#<host>
   sudo nixos-rebuild switch   --flake .#<host>
   ```
4. User config (graphical hosts only), no rebuild needed:
   ```sh
   nix run .#home-manager -- switch --flake .#oca@<host>
   ```
5. Set the account password out of band (`passwd`) — no password is committed.

Because each host imports its own `hardware-configuration.nix`, the flake will
not evaluate until that file exists for that host. That is intentional: it fails
loudly instead of silently building a system with no filesystems.

## Status

- **Not evaluated, not built.** The authoring machine has no `nix` binary, so
  `nix flake check` has never run and `flake.lock` does not exist yet. Treat the
  first build on each host as the real validation.
- **Feature set is intentionally empty.** There is a baseline system
  (bootloader, firmware, NetworkManager, locale, Nix settings) and nothing else —
  no desktop environment, shell, browser, editor or agent tooling. Those get
  added as `modules/features/*` plus bundles under `modules/attrs/*`, imported by
  the hosts that want them.
- **Per-host hardware configs are absent** until generated on the machines.
