---
name: sunflake-architecture
description: How sunflake is declared: the flake as composition root, system and home as separate closures, and Flatpak as the one deliberate exception.
---

# sunflake's declaration model

Sunflake is not a NixOS configuration with a home-manager add-on. It is a
**composition root** that registers modules, plus two separate activations that
consume them.

## The one-sentence model

> `flake.nix` wires inputs; `import-tree` discovers modules; each module
> registers a definition; a host selects a subset. The system and the home
> directory are two independent closures, activated by two different commands.
> Anything that must be mutable at runtime is explicitly named and kept outside
> Nix.

The recurring rule behind most of the shape below is **one writer per path**. If
a file has to change at runtime, it is handed to exactly one program and kept out
of Nix. If two writers can reach it, the failure surfaces on the next reload or
switch, not at evaluation.

## Three declaration surfaces

| Surface | Declared in | Built by | Activated into |
| --- | --- | --- | --- |
| Flake composition | `flake.nix`, every `.nix` under `modules/` | `flake-parts` + `import-tree` | flake outputs (`nixosConfigurations`, `homeConfigurations`, `rigs`, `checks`, `packages`) |
| System | `modules/system`, `modules/features`, `modules/hosts` | NixOS module system | `/run/current-system`, a system generation |
| User | `home/*.nix` | Home Manager | `$HOME` symlinks, the user profile, `systemd --user` |
| Runtime state | deliberately **not** declared | the owning program | e.g. `~/.config/hypr/scheme/current.lua`, `/var/lib/flatpak` |

`flake.nix` is thin on purpose:

```nix
inputs.nixpkgs.lib.recursiveUpdate rig (
  inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules)
)
```

`import-tree` auto-imports every `.nix` under `modules/`; `flake-parts` collects
what those modules register. The rig output is merged in alongside the NixOS
outputs — the agent tooling is another flake output, not a NixOS module.

## How a host is assembled

`flake.nixosConfigurations.<host>` is a **selection**, not a definition. For
`portable`:

```nix
self.nixosModules.core            # boot, hardware, locale, network, nix, cli
self.nixosModules.shell           # fish + direnv, system side
self.nixosModules.graphical       # bundle: graphics, audio, bluetooth, fonts, session
self.nixosModules.power           # laptops only
self.nixosModules.hyprland
self.nixosModules.sddm
self.nixosModules.opencode
self.nixosModules.ricebuddy
self.nixosModules.proton
self.nixosModules.flatpak
self.nixosModules.rebuild
self.nixosModules.portableConfiguration
```

Each layer assumes only the ones below it:

1. **`core`** — a machine that boots, plus the CLI toolbelt. Every host.
2. **The shell** — fish/starship/direnv, system side. Every host, `server` too.
3. **`graphical`** — a machine with a display: GPU stack, audio, bluetooth,
   fonts, portals and session plumbing. `tower`, `portable`.
4. **`power`** — battery, backlight, power profiles. `portable` only.
5. **`hyprland` + `sddm`** — the compositor and the greeter.
6. **`home/caelestia` + `home/hyprland`** — the user's desktop.

Two rules make composition safe:

- **Every module carries `key = "sunflake:<name>"`.** The module system drops
  duplicates that share a key, so a bundle and a host can import the same module
  without applying it twice.
- **Everything under `modules/` must be a flake-parts module.** A plain NixOS
  module is wrapped as `flake.nixosModules.<name> = { ... }: { ... }`. A path
  containing `/_` is skipped by import-tree, which is how
  `_hardware-configuration.nix` stays a plain NixOS module imported by its host.

`home/` sits outside `modules/` for the same reason: those files are Home Manager
modules, not flake-parts ones. A plain NixOS module placed under `modules/`
without the underscore is imported as a flake-parts module, where `modulesPath`
and `pkgs` do not exist, and every host dies on infinite recursion.

## Home Manager

### What it is for

Home Manager is the **user-scope half of the same declarative model**, not "the
rest of the config". It owns what NixOS deliberately does not:

- files in `$HOME` — `xdg.configFile`, `programs.*`
- per-user packages — `home.packages`
- `systemd --user` units and targets
- session environment — `systemd.user.sessionVariables` → `environment.d`
- application preferences — fish, starship, btop, Ghostty, the Hyprland Lua tree,
  the Zen profile

It cannot touch `/etc`, enable a system service, load a kernel module, create
users, or set the login shell. Those are system-side.

### Why standalone

`modules/home-manager.nix` builds `flake.homeConfigurations` directly; it does
**not** embed `home-manager.users.user` inside a NixOS module. Reasons:

1. **Independent lifecycle** — `home-manager switch` runs as the user, needs no
   root, and does not activate the system.
2. **Separate closure** — a broken home config cannot prevent a system switch.
   `rebuild all` does the system first for exactly this reason.
3. **Independent rollback** — home generations are their own history.
4. **Same nixpkgs** — the `home-manager` input follows `nixpkgs`, and the
   configs use `inputs.nixpkgs.legacyPackages.x86_64-linux`.

Costs, stated plainly:

- `nix flake check` **does not evaluate** home configurations. Build one:
  `nix build .#homeConfigurations."user@<host>".activationPackage`.
- The system's `nixpkgs.config.allowUnfreePredicate` does not carry into the home
  config, because the home side gets the plain package set. An unfree user
  package needs its own handling.
- `home-manager` has no remote mode, so `user@server` is switched on the server.
- Deployment is two commands; `rebuild` hides that, but does not remove it.

### How it is declared

```nix
"user@portable" = inputs.home-manager.lib.homeManagerConfiguration {
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  modules = [
    inputs.caelestia.homeManagerModules.default
    ../home/common.nix      # graphical shared
    ../home/shell.nix       # every host
    ../home/hyprland.nix
    ../home/caelestia.nix
    ../home/browser.nix
    ../home/portable.nix    # identity only
  ];
  extraSpecialArgs = { inherit inputs; };
};
```

- `user@server` gets only `home/shell.nix` and `home/server.nix`.
- `home/<host>.nix` sets `home.username` and `home.homeDirectory`.
- `home/common.nix` sets `home.stateVersion` for the graphical hosts;
  `home/server.nix` sets it for the server.
- `extraSpecialArgs` is how `home/browser.nix` reaches `inputs.zen-browser`.

### What activation produces

- `~/.config/*` → symlinks into `...-home-manager-files` (read-only store paths).
- `~/.nix-profile` → the user environment from `home.packages`.
- `~/.config/systemd/user/*.service` and target wants.
- `~/.config/environment.d/10-home-manager.conf` from
  `systemd.user.sessionVariables`.

A GUI edit to an HM-owned file fails by design. The tree uses `force = true`
where it wants the ownership to be explicit — for example
`caelestia/shell.json`.

### The system/home boundary

| Question | System | Home |
| --- | --- | --- |
| Exists before login? | yes | no |
| Shared by every account? | yes | no |
| Device, kernel module, bootloader, network service? | yes | no |
| Dotfile, alias, theme, user service? | no | yes |
| Needs root to change? | yes | no |
| Rolled back independently? | system generation | home generation |

Examples: `programs.fish.enable` + `users.defaultUserShell` are **system**; fish
aliases, starship and direnv hooks are **home**. `programs.hyprland.enable`,
UWSM and portals are **system**; the Hyprland config tree is **home**.
`services.gvfs` is **system**; Thunar and `pavucontrol` are **home**.

## Flatpak

### Why a second package manager

Policy: Flatpak is for **GUI apps nixpkgs does not carry or carries badly, and
apps that must track upstream faster than a rebuild**. CLI tools, services and
anything that can be a Nix package or flake input stay in Nix. This is a
documented exception, not a second default.

Only `tower` and `portable` import `modules/features/flatpak`: nixpkgs'
`services.flatpak` asserts `xdg.portal.enable`, and `server` has no portal layer.

### Two layers

| Layer | Comes from | Provides |
| --- | --- | --- |
| Engine | nixpkgs `services.flatpak` | the `flatpak` binary, bubblewrap/fuse, polkit, exports on `XDG_DATA_DIRS`, the portal assertion |
| Driver | `nix-flatpak` input | `packages`, `remotes`, `overrides`, the reconciliation service |

Enabling only the first gives the command with no declarative management.
Enabling only the second has nothing to install into.

### The knobs

| Option | Value | Why |
| --- | --- | --- |
| `packages` | `me.proton.Mail`, `me.proton.Pass`, `com.protonvpn.www` | the declared floor; an app earns a place only when nixpkgs has no good package. The Proton trio is there because `nixos-26.05` does not carry their releases. They are Flathub community builds, not official Proton apps. |
| `remotes` | default Flathub | the only remote this tree wants |
| `update.onActivation` | `false` | a switch stays idempotent and does not depend on the network |
| `uninstallUnmanaged` | `false` (default) | hand-installed apps survive; the declaration is a floor, not a manifest |
| `uninstallUnused` | `true` | orphan runtimes are reclaimed from `/var/lib/flatpak` |
| `overrides.settings.global` | Wayland-only sockets; cursor theme | keeps XWayland apps out of fractional-scaling blur; the cursor is the one thing that must cross the sandbox |
| `overrides.settings."me.proton.Pass"` | `wayland`, `x11` | Pass's clipboard library asks for the X11 socket even under Wayland; app overrides win over `global`, so this re-adds it for Pass alone |

The custom weekly timer is separate from `services.flatpak.update.auto`: the
built-in timer only walks declared `packages`, and the list is a floor. The
custom timer runs `flatpak update --system` and `flatpak uninstall --system
--unused`, so it also covers hand-installed apps. It is `Persistent=true` and
randomized, so a run missed while the laptop slept fires after resume.

### How reconciliation works

```
Nix options ──► desired-state JSON ──► flatpak-managed-install.service
                                             │
                   compares with /nix/var/nix/gcroots/flatpak-state.json
                                             │
                   ┌─────────────────────────┴──────────────────────┐
                   │                                                │
             install missing declared apps                 remove apps that were
             add/update remotes                            declared before but are
             write override files                          no longer declared
                   │                                                │
                   └──────────────► new state symlink ◄─────────────┘
```

The service is a oneshot wanted by `default.target` (which resolves to
`graphical.target` on these hosts). It runs at boot and when the unit changes —
and changing `packages`, `remotes` or `overrides` changes the generated script
inside the unit, so a rebuild that changes the declaration does run it. A rebuild
with no Flatpak change leaves it alone.

It trusts its own recorded state rather than inspecting reality. Consequences:

- **Adding** an app installs it.
- **Removing** an app from the list uninstalls it, even with
  `uninstallUnmanaged = false`, because it was managed before.
- **Manually uninstalling** a declared app can go unnoticed: the state file still
  lists it. Force reconciliation with
  `sudo systemctl start flatpak-managed-install`, or remove/re-add the app.
- **Hand-installed** apps are untouched by the declaration; only the weekly timer
  updates them.

### Rebuild, timer, rollback

| Question | Answer |
| --- | --- |
| Does a rebuild install a newly declared app? | yes, when the declaration changed |
| Does a rebuild upgrade an existing app? | **no** — `update.onActivation = false` |
| Does a rebuild apply remotes/overrides? | yes, when the reconciler runs |
| What upgrades apps? | the weekly `flatpak-autoupdate.timer`, or `flatpak update` |
| Does a rollback downgrade an app? | **no** — apps live in `/var/lib/flatpak`, outside the store |
| Does `nix.gc` reclaim Flatpak apps? | **no** — state is outside the Nix store |

The declaration pins **presence**, not **version**. If a version must be pinned,
use `commit = "..."` in `packages`; changing the pin then takes effect on
rebuild. Caveat: the raw weekly `flatpak update` will move a pinned app off its
commit, so a pin needs the timer to become pin-aware.

### Adding or removing an app

Edit `modules/features/flatpak/default.nix`:

```nix
packages = [
  "com.obsproject.Studio"                      # from Flathub, floating version
  { appId = "im.riot.Riot"; commit = "..."; }  # pinned version
];
```

Then `rebuild sys`. Do not add it to `environment.systemPackages`; that is a
different package manager.

## The verbs

`rebuild` is installed system-side so it still works when the home config it
repairs is broken. It resolves the checkout at runtime (`SUNFLAKE_DIR`, the repo
you are in, or `~/Projects/sunflake`) and warns about untracked files.

```sh
rebuild          # usage
rebuild sys      # sudo nixos-rebuild switch --flake <repo>#<host>
rebuild home     # home-manager switch --flake <repo>#user@<host>
rebuild all      # system, then home
rebuild check    # nix flake check
rebuild dry      # sudo nixos-rebuild dry-build
rebuild news     # home-manager news
rebuild fmt      # nix fmt
rebuild env      # print the resolved repo, host and user
```

`rebuild sys` does not touch the home generation. `rebuild home` does not touch
the system. Only `rebuild all` does both, and it does the boot-critical half
first on purpose.

## Where does a change belong?

| Change | Surface |
| --- | --- |
| Bootloader, kernel module, filesystem, network service | system |
| A package every account needs, or a daemon | system `environment.systemPackages` / a feature |
| A user's dotfile, alias, theme, shell config | home |
| A package only this user needs | home `home.packages` |
| A `systemd --user` service (shell, polkit agent, cliphist) | home |
| A GUI app nixpkgs does not carry | Flathub via `modules/features/flatpak` |
| A CLI tool or anything with a Nix package | Nix — system or home, never Flatpak |
| A version that must be pinned | `flake.lock` (Nix) or `commit` (Flatpak) |
| Secrets | nowhere in this repository |

## Traps specific to this model

- **The flake reads the git-tracked tree.** `git add` a new module before
  evaluating, or every command silently uses the old tree.
- **`nix flake check` does not evaluate home configs.** Build
  `.#homeConfigurations."user@<host>".activationPackage` for that.
- **A path with two writers fails late.** Before owning one, check who else
  writes it. The known runtime writers are the caelestia CLI
  (`scheme/current.lua`, theme files), the shell's settings GUI (`shell.json`),
  and Flatpak itself (`/var/lib/flatpak`).
- **The system's unfree allowance is not inherited by home.** `pkgs` on the
  standalone home side is the plain package set.
- **Flatpak state is outside the store.** GC does not reclaim it, and rollback
  cannot restore an app version.
- **`home.sessionVariables` only reaches login shells.** GUI apps and session
  services need `systemd.user.sessionVariables` (which writes `environment.d`).

## Where to go next

- `sunflake-conventions` — the module tree, the check loop, and the traps that
  make an edit silently not apply.
- `sunflake-install` — first install on a machine, which is not a rebuild.
- `sunflake-hyprland` — the desktop's ownership map and the shell's schema.
- `README.md` — the human view: layout, layers, status and the Deferred list.
- `nixos-operations` — generic NixOS module and operational guidance.

## Quick answers

- **I changed a dotfile and `rebuild sys` did nothing.** The home generation is
  separate: run `rebuild home` or `rebuild all`.
- **I added an app and the rebuild did not upgrade it.** Rebuilds converge
  presence; versions move on the weekly timer or `flatpak update`.
- **My new module is invisible.** It is untracked: `git add` it.
- **Where does this package go?** System if shared/device/service; home if
  per-user; Flatpak only if nixpkgs lacks it or it must track upstream.
- **Why did the app come back after I removed it?** Check whether it is still in
  `services.flatpak.packages` or was installed by hand outside the declaration.
