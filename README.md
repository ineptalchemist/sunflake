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
flake.lock                    pinned inputs (nixpkgs 26.05, flake-parts,
                              import-tree, nixos-hardware, home-manager)
modules/
  systems.nix                 which platforms flake-parts evaluates
  home-manager.nix            instantiates home/ as flake.homeConfigurations
  system/                     the shared baseline
    core/                     umbrella module every host imports
    boot/ hardware/ locale/ network/ nix/    thin seams, each overridable
  hosts/<host>/
    default.nix               the `flake.nixosConfigurations.<host>` output
    configuration.nix         host-specific NixOS module
    _hardware-configuration.nix   PLACEHOLDER — regenerate per machine
home/                         standalone home-manager configs (NOT under modules/)
  common.nix  tower.nix  portable.nix
```

Three conventions worth knowing:

- **`key = "sunflake:<name>"`** — flake-parts drops duplicate modules carrying
  the same key, which is what makes it safe for bundles to import each other.
- **Everything under `modules/` must be a flake-parts module.** `home/` is
  outside the tree for that reason.
- **A `_` prefix means "not a module".** import-tree ignores any path containing
  `/_`, so `_hardware-configuration.nix` is skipped by the auto-importer and
  reaches NixOS only through its host's `configuration.nix`, which imports it
  explicitly. Without the underscore, import-tree evaluates the file as a
  flake-parts module — where `modulesPath` and `pkgs` don't exist, so the lookup
  falls back to `_module.args` and evaluation dies on infinite recursion.

## Hosts

| host       | role     | notes                                             |
| ---------- | -------- | ------------------------------------------------- |
| `tower`    | desktop  | NVIDIA RTX 3070 Ti, open kernel modules           |
| `portable` | laptop   | per-model quirks not chosen yet                   |
| `server`   | headless | no desktop modules, no home-manager configuration |

All three assume UEFI (systemd-boot) and the `oca` account.

## Hardware configurations are placeholders

Each host's `_hardware-configuration.nix` is a hand-written stub, not generated
output: invented `/dev/disk/by-label/*` targets and empty kernel-module lists.
It exists so the module tree can be evaluated on a machine that is not the host.
**It will not boot.** On each machine:

```sh
sudo nixos-generate-config --show-hardware-config \
  > modules/hosts/<host>/_hardware-configuration.nix
```

Then commit it — it is machine-specific and this repo is private. Re-run
generate-config after a hardware change rather than editing it by hand.

## Building

```sh
sudo nixos-rebuild dry-build --flake .#<host>
sudo nixos-rebuild switch   --flake .#<host>

# user config on the graphical hosts, no rebuild needed:
nix run .#home-manager -- switch --flake .#oca@<host>
```

Set the account password out of band (`passwd`) — none is committed.

## Status

Validated 2026-10-16 on the authoring machine (Ubuntu 24.04 WSL, Nix 2.35.3,
multi-user, sandboxed builds):

- `nix flake check` — **all checks passed**: all three `nixosConfigurations`,
  every `nixosModules` output, and `homeConfigurations`.
- `nixosConfigurations.<host>.config.system.build.toplevel.drvPath` evaluates
  for `tower`, `portable` and `server`.
- Both `homeConfigurations` evaluate. They build an *identical* generation —
  `home/tower.nix` and `home/portable.nix` are still empty.
- Nothing has been **built** (no system closure) and nothing has booted. The
  real validation is still the first rebuild on each host.

The feature set is intentionally empty: a baseline system (bootloader,
firmware, NetworkManager, locale, Nix settings) and nothing else — no desktop
environment, shell, browser, editor or agent tooling. Those arrive as
`modules/features/*` plus bundles in `modules/attrs/*`, imported by the hosts
that want them.
