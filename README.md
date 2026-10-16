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
flake.lock                    pinned inputs (nixpkgs 26.05, flake-parts, import-tree,
                              nixos-hardware, home-manager, caelestia)
modules/
  systems.nix                 which platforms flake-parts evaluates
  home-manager.nix            instantiates home/ as flake.homeConfigurations
  system/                     everything shared, one concern per directory
    core/                     umbrella module every host imports
    boot/ hardware/ locale/ network/ nix/     the bootable baseline
    graphics/ audio/ bluetooth/ fonts/        a machine with a display…
    session/                                  …and the session it runs
    power/                                    battery + backlight (laptops only)
  attrs/                      bundles: pure composition, no settings of their own
    graphical/                graphics + audio + bluetooth + fonts + session
  features/                   an application plus the requirements it brings
    hyprland/                 the compositor (its user config: home/hyprland.nix)
  hosts/<host>/
    default.nix               the `flake.nixosConfigurations.<host>` output
    configuration.nix         host-specific NixOS module
    _hardware-configuration.nix   PLACEHOLDER — regenerate per machine
home/                         standalone home-manager configs (NOT under modules/)
  common.nix  hyprland.nix  caelestia.nix  tower.nix  portable.nix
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

## Layers

Each layer assumes only the ones below it, which is what keeps the tree
rearrangeable:

1. **`core`** — a machine that boots: bootloader, filesystems, network, locale,
   Nix settings, an account. Every host.
2. **`graphical`** — a machine with a display: GPU stack, sound, bluetooth,
   fonts, XDG session plumbing. `tower` and `portable`.
3. **`power`** — laptops only: battery, backlight, power profiles. `portable`.
4. **The desktop shell** — Caelestia, wired in `home/caelestia.nix` through
   upstream's own home-manager module (`programs.caelestia`). It installs the
   shell and runs it as a systemd user service. It is *not* the Caelestia
   dotfiles: no Hyprland config, no fonts, no portals come with it.
5. **The compositor** — Hyprland: `modules/features/hyprland` on the system
   side (`programs.hyprland` with UWSM) and `home/hyprland.nix` for the
   session's own configuration, written in Lua. Enabling it also brings the
   compositor's `xdg.portal` entry and its portal config, so screen sharing
   needs no separate wiring.

## Starting the session

There is no display manager. Log in at the console and start the compositor
yourself:

```sh
uwsm start hyprland-uwsm.desktop
```

UWSM runs the compositor as a systemd user service and brings up
`graphical-session.target` — which is what starts the desktop shell, the polkit
agent and clipboard history. Nothing else starts that target, so launching
Hyprland any other way leaves you with a bare compositor and no shell.

Doing that automatically on tty1 is deliberately *not* configured yet: a
failing auto-start is a login loop. Once the session is known to work, add this
to `~/.bash_profile` (or `~/.zprofile`):

```sh
if [ -z "$WAYLAND_DISPLAY" ] && [ "$(tty)" = "/dev/tty1" ]; then
  exec uwsm start hyprland-uwsm.desktop
fi
```

## Hosts

| host       | role     | notes                                             |
| ---------- | -------- | ------------------------------------------------- |
| `tower`    | desktop  | NVIDIA RTX 3070 Ti, open kernel modules           |
| `portable` | laptop   | LG Gram; the only host importing `power`          |
| `server`   | headless | `core` only — none of the graphical layer         |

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

## Working on this tree

```sh
nix fmt                # format every .nix file (nixfmt, RFC 166 style)
nix fmt -- --ci        # the same, but exit non-zero if anything is unformatted
nix flake check        # evaluate every output
```

Formatting note: `nixos-generate-config` output does not match the formatter's
style — it writes single-line argument sets and lists — so run `nix fmt` after
regenerating a hardware configuration, or the tree sits dirty for no reason.

## First install on a machine

`nixos-rebuild` below is for a machine that already runs NixOS. The first
install runs `nixos-install` from the installer ISO instead, and five things
have to be right:

1. **Secure Boot off.** NixOS's systemd-boot is unsigned, so firmware with
   Secure Boot enabled refuses it. Most laptops ship with it on — turn it off
   in firmware setup, or sign the bootloader with `lanzaboote` (extra setup,
   deliberately not part of this config).
2. **The repo has to be on the machine.** There is no git remote yet, so carry
   it over (USB stick). `nixos-install --flake` fetches the *inputs* from the
   network, so bring the installer online first (`nmtui`).
3. **Generate the real hardware config, then `git add` it.**
   ```sh
   sudo nixos-generate-config --show-hardware-config \
     > <repo>/modules/hosts/<host>/_hardware-configuration.nix
   git -C <repo> add -A     # a flake in a git tree sees only tracked files
   ```
   The committed stub has invented device paths and empty module lists. This
   step is also what supplies the initrd's `availableKernelModules` and
   `hardware.cpu.*.updateMicrocode` — neither is on by default. Skipping the
   `git add` fails *silently*: the flake is read as the tracked tree, so the
   new file does not exist as far as `nixos-install` is concerned. (Copying the
   repo without `.git/` avoids the trap altogether.)
4. **Install.** `nixos-install` prompts for a root password, and unlike
   `nixos-rebuild` it takes the machine before the first rebuild.
   ```sh
   sudo nixos-install --flake <repo>#<host>
   ```
5. **Give the account a password.** No password is committed and NixOS locks
   an account whose shadow entry is empty, so the installed system has no way
   in: `oca` is locked, and `sudo` needs a password anyway. The root password
   from step 4 is how you get to the console:
   ```sh
   passwd oca
   ```

## Building

Before the first switch, two things must be true on the machine, because the
config deliberately commits no credentials:

- **The account needs a password.** No password option is set, and NixOS locks
  an account whose shadow entry has none — so with
  `security.sudo.wheelNeedsPassword` at its default `true`, a passwordless `oca`
  can neither log in at the console nor `sudo`. Set it in the installer, or from
  the installer shell before the first reboot with `passwd oca`. Rebuilds never
  clear it (`users.mutableUsers` is `true`, so an existing shadow entry survives).
- **`server` needs its key.** It is key-only by design, with no password
  fallback over SSH, so the committed key is the only way in. It is the WSL
  workstation's `~/.ssh/id_ed25519.pub` — replace it if that key rotates. A lost
  key plus no console means booting the installer to get back in.

```sh
sudo nixos-rebuild dry-build --flake .#<host>
sudo nixos-rebuild switch   --flake .#<host>

# user config on the graphical hosts, no rebuild needed:
nix run .#home-manager -- switch --flake .#oca@<host>
```

From the WSL box, deploying to `server` over SSH — no root key is installed, so
sudo goes over the wire:

```sh
nixos-rebuild switch --use-remote-sudo --target-host oca@server --flake .#server
```

The generated `_hardware-configuration.nix` also carries things nothing else
supplies: `hardware.cpu.{intel,amd}.updateMicrocode` (off by default) and the
initrd's `availableKernelModules`. Regenerating it per machine is not optional
bookkeeping — without those the machine does not boot.

## Status

Validated 2026-10-16 on the authoring machine (Ubuntu 24.04 WSL, Nix 2.35.3,
multi-user, sandboxed builds):

- `nix flake check` — **all checks passed**: all three `nixosConfigurations`,
  every `nixosModules` output, and `homeConfigurations`.
- `config.warnings` is empty for all three hosts.
- **`server` and `portable` build**: full system closures, initrd included. That
  runs NixOS's `system.checks` as build dependencies, so sshd machine-validates
  its own config on `server`.
- The built `portable` system was inspected rather than assumed: the pipewire,
  bluetooth, upower, power-profiles, rtkit and udisks2 units are wired;
  `gtk.portal` and `gnome-keyring.portal` are published; all four font packages
  are registered in `etc/fonts/conf.d/00-nixos-cache.conf`; and `oca` is in
  wheel/networkmanager/video/render/input.
- Both `homeConfigurations` evaluate and build an *identical* generation —
  `home/tower.nix` and `home/portable.nix` are still empty.
- `tower` has **not** been built (it pulls the NVIDIA driver), and **nothing has
  booted**. The first rebuild on each machine is still the real test.
- The desktop shell (Caelestia) is wired but cannot start yet: nothing reaches
  `graphical-session.target` until the session is started with UWSM (see
  "Starting the session"). Taking upstream's module costs a source build —
  measured by dry run: 8 derivations built (Quickshell 0.3.2 from their git
  master, `m3shapes`, `cpptrace`, the shell) plus 1.0 GiB download / 3.8 GiB
  unpacked. Its reported version is `1.0.0`, a hardcoded literal upstream never
  bumps — the flake revision is the real identity.
- `caelestia` now **follows our nixpkgs**, reversing an earlier decision to let
  it bring its own. Evidence, not assumption: the two branches agree on
  everything the shell compiles against (`qt6.qtbase` 6.11.2,
  `hyprland-qt-support` 0.1.0, `hyprland-qtutils` 0.1.5) and differ only in
  Hyprland, which the shell consumes as a runtime `PATH` dependency rather than
  a link. Verified after the change: everything still builds, the home closure
  now contains only `hyprland-0.55.4`, the shell binary references that same
  version as the compositor, and **zero** paths come from the old
  nixos-unstable revision — the second nixpkgs is gone, not merely unused.
- The compositor landed and everything evaluates with zero warnings on both
  system and home-manager side. Two things worth knowing: `withUWSM = true`
  makes the uwsm module set `services.dbus.implementation = "broker"`, replacing
  the classic dbus daemon; and the session's Lua config was written against
  Hyprland 0.55.4's own `example/hyprland.lua` rather than from memory, because
  a wrong dispatcher name is a config that fails to load.

Two things the config deliberately does not contain, because they cannot be
guessed: the real per-machine hardware configuration, and microcode updates
(`hardware.cpu.*.updateMicrocode` is off by default and only
`nixos-generate-config` turns it on).

The feature set is intentionally empty: a baseline system (bootloader,
firmware, NetworkManager, locale, Nix settings) and nothing else — no desktop
environment, shell, browser, editor or agent tooling. Those arrive as
`modules/features/*` plus bundles in `modules/attrs/*`, imported by the hosts
that want them.
