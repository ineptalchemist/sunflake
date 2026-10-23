# sunflake

A dendritic NixOS configuration.

[`flake-parts`](https://github.com/hercules-ci/flake-parts) composes the flake
outputs and [`import-tree`](https://github.com/denful/import-tree) auto-imports
every `.nix` file under `modules/` as a flake-parts module. Adding a file adds a
module — there is no import list to keep in sync.

Started 2026-10-16 as a clean slate; independent of the earlier `solflake`
experiment, which is a separate directory.

## Layout

```
flake.nix                     inputs + `import-tree ./modules`
flake.lock                    pinned inputs
AGENTS.md                     agent entry point: points at README + the rig
rigup.toml                    rigup rig: agent skills as a flake output
riglets/                      the riglets that rig bundles
docs/                         reference docs (partitioning, srt)
plan/                         working notes and plans, indexed in plan/README.md
wallpapers/                   the source images installed into ~/Pictures
modules/
  systems.nix                 which platforms flake-parts evaluates
  formatter.nix               what `nix fmt` runs
  home-manager.nix            instantiates home/ as flake.homeConfigurations
  system/                     everything shared, one concern per directory
    core/                     umbrella module every host imports
    boot/ hardware/ locale/ network/ nix/     the bootable baseline
    cli/                                      the terminal toolbelt every host carries
    graphics/ audio/ bluetooth/ fonts/        a machine with a display…
    session/                                  …and the session it runs
    power/                                    battery + backlight (laptops only)
  attrs/                      bundles: pure composition, no settings of their own
    graphical/                graphics + audio + bluetooth + fonts + session
  features/                   an application plus the requirements it brings
    sddm/                     display manager (SDDM's Qt6 greeter)
    shell/                    fish + starship + direnv (all three hosts)
    hyprland/                 the compositor (its user config: home/hyprland.nix)
    opencode/                 the harness, launched with the rig as context
    rebuild/                  `rebuild` — the two switches, plus launcher entries
    ricebuddy/                the ricebuddy buddy's instantiation of buddybox
    proton/                   the Proton VPN's system side (NM plugin, rp_filter)
    flatpak/                  declared Flatpak apps + weekly auto-update (desktop hosts)
  hosts/<host>/
    default.nix               the `flake.nixosConfigurations.<host>` output
    configuration.nix         host-specific NixOS module
    _hardware-configuration.nix   PLACEHOLDER — regenerate per machine
  checks/                     flake checks for what a build cannot observe
    hypr-lua/                 parses and loads the compositor's tree, drives the gestures
home/                         standalone home-manager configs (NOT under modules/)
  common.nix  shell.nix  wallpapers.nix  hyprland.nix  caelestia.nix  browser.nix
  tower.nix  portable.nix  server.nix
  hypr/                       the compositor's Lua config tree — deployed to ~/.config/hypr/
  hypr-vars.lua hypr-user.lua the compositor overrides — deployed to ~/.config/caelestia/
```

Three conventions worth knowing:

- **`key = "sunflake:<name>"`** — flake-parts drops duplicate modules carrying
  the same key, which is what makes it safe for bundles to import each other.
- **Everything under `modules/` must be a flake-parts module.** `home/` is
  outside the tree for that reason.
- **A `_` prefix means "not a module".** import-tree ignores any path containing
  `/_`, so `_hardware-configuration.nix` reaches NixOS only through its host's
  `configuration.nix`. Without the underscore it is imported as a flake-parts
  module, where `modulesPath` and `pkgs` do not exist, and every host dies on
  infinite recursion.

## Notes and plans

`docs/` holds the long-form reference docs; `plan/` holds the working notes that
used to live outside the repository. [`plan/README.md`](plan/README.md) is the
index, with a status per note and the list of things that are deliberately *not*
in Git (keys, tokens, browser profiles). Read it before rediscovering a result.

The wallpapers are part of the tree for the same reason: `wallpapers/` holds the
images and `home/wallpapers.nix` links them into `~/Pictures/Wallpapers`, where
Caelestia finds them. A fresh home starts on
`ismail-inceoglu-eytamsa.jpeg`; an existing selection is left alone.

## Layers

Each layer assumes only the ones below it:

1. **`core`** — a machine that boots: bootloader, filesystems, network, locale,
   Nix settings, an account, and the terminal toolbelt
   (`modules/system/cli`). Every host.
2. **The shell** — fish (the account's login shell), starship and direnv:
   `modules/features/shell` system-side, `home/shell.nix` as the user config.
   Not part of the graphical layer — `server` has it too.
3. **`graphical`** — a machine with a display: GPU stack, sound, bluetooth,
   fonts, XDG session plumbing. `tower` and `portable`.
4. **`power`** — laptops only. `portable`.
5. **The compositor** — Hyprland: `modules/features/hyprland` system-side, and
   `home/hyprland.nix` plus the `home/hypr/` tree for the session's own Lua
   configuration — Caelestia's modules, kept close to upstream, with this tree's
   deltas in `hypr-vars.lua` / `hypr-user.lua`. Window borders, blur, shadow and
   rounding follow the shell's colour scheme through
   `~/.config/hypr/scheme/current.lua` — the one file in that directory the
   caelestia CLI owns rather than Home Manager. Enabling it also brings the
   compositor's `xdg.portal` entry and portal config. A display manager — SDDM,
   in `modules/features/sddm` — starts it.
6. **The desktop shell** — Caelestia, in `home/caelestia.nix`, through upstream's
   own home-manager module. It installs the shell and runs it as a systemd user
   service. It is *not* the Caelestia dotfiles: no Hyprland config, fonts or
   portals come with it. Its CLI is also the machine's theming engine: on every
   scheme change it writes the terminal palette, btop's theme, fuzzel's config
   and the GTK/Qt colours — see `home/caelestia.nix` and the `theme` block in
   `programs.caelestia.cli.settings`.

## Hosts

| host       | role     | notes                                      |
| ---------- | -------- | ------------------------------------------ |
| `tower`    | desktop  | NVIDIA RTX 3070 Ti, open kernel modules    |
| `portable` | laptop   | LG Gram; the only host importing `power`   |
| `server`   | headless | `core` + the shell layer; no graphical layer, and a shell-only `user@server` home config |

All three assume UEFI (systemd-boot) and a single normal account named `user`.

## Working on this tree

```sh
nix fmt                # format every .nix file (nixfmt, RFC 166 style)
nix fmt -- --ci        # the same, but exit non-zero if anything is unformatted
nix flake check        # systems, checks and packages — not the home configs

# Home configs are only evaluated by building one:
nix build .#homeConfigurations."user@<host>".activationPackage
```

`nixos-generate-config` output does not match this style — it writes
single-line argument sets and lists — so run `nix fmt` after regenerating a
hardware configuration, or the tree sits dirty for no reason.

## First install on a machine

`nixos-rebuild` (below) needs a machine already running NixOS. A first install
runs `nixos-install` from the installer ISO instead, with four things right.
The btrfs layout and agent workspace proposed for `portable` are in
[`docs/partitioning.md`](docs/partitioning.md); the steps below are the generic
install sequence.

1. **Secure Boot off.** NixOS's systemd-boot is unsigned, so firmware with
   Secure Boot enabled refuses it. Most laptops ship with it on — turn it off in
   firmware setup, or sign the bootloader with `lanzaboote` (extra setup,
   deliberately not part of this config).
2. **Get the repo onto the machine, and the installer online.**
   `nixos-install --flake` fetches the flake's *inputs* from the network, so
   bring the installer up first (`nmtui`). The repo lives at
   `github.com/ineptalchemist/sunflake` and is private, so cloning on the
   installer needs credentials; a copy on a USB stick avoids that entirely and
   is the simpler route for a first install.
3. **Regenerate the hardware config, and `git add` it.** Each host's
   `_hardware-configuration.nix` is a hand-written stub with invented device
   paths and empty module lists: **it will not boot.** It is also what supplies
   the initrd's `availableKernelModules` and the CPU microcode, neither of which
   is on by default.
   ```sh
   sudo nixos-generate-config --show-hardware-config \
     > <repo>/modules/hosts/<host>/_hardware-configuration.nix
   git -C <repo> add -A
   ```
   The `git add` matters: a flake in a git tree is read as the *tracked* tree, so
   an uncommitted file is silently invisible to `nixos-install`.
4. **Install, then set a password.** No password is committed, and NixOS locks
   an account whose shadow entry is empty — so until `passwd` runs, `user` can
   neither log in at the console nor `sudo`.
   ```sh
   sudo nixos-install --flake <repo>#<host>   # prompts for a root password
   passwd user                                 # at the console as root
   ```

   Every host declares this account as `user`. If the installer created a
   different name, change it everywhere it is named — the host's
   `configuration.nix`, `home/<host>.nix` (all three hosts have one now), and
   the matching `"<user>@<host>"` key in `modules/home-manager.nix` — or the
   machine ends up with two accounts.

## Building and deploying

```sh
sudo nixos-rebuild dry-build --flake .#<host>
sudo nixos-rebuild switch   --flake .#<host>

# user config on any host, no rebuild needed:
nix run .#home-manager -- switch --flake .#user@<host>
```

On all three hosts, `rebuild` (`modules/features/rebuild`) wraps both switches.
It resolves the checkout at runtime — a run from inside the repo, else
`SUNFLAKE_DIR`, else `~/Projects/sunflake` — so it works from any directory:

```sh
rebuild          # usage
rebuild sys      # sudo nixos-rebuild switch
rebuild home     # home-manager switch
rebuild all      # system, then home
rebuild check    # nix flake check
```

The same actions are launcher entries on the graphical hosts, each opening a
terminal for the sudo prompt.

From the workstation, to `server` — it is key-only, with no root key installed,
so sudo goes over the wire:

```sh
nixos-rebuild switch --use-remote-sudo --target-host user@server --flake .#server
```

That carries the system configuration only. `home-manager` has no remote mode,
so `user@server` is switched *on the server*, from a checkout there (`rebuild
home`, or `nix run .#home-manager -- switch --flake .#user@server`); without one,
the server keeps the home generation it last activated. The same is true for a
change to `home/shell.nix` anywhere: build it with `nix build
.#homeConfigurations."user@<host>".activationPackage` — `nix flake check` does
not evaluate home configurations — then switch it on the machine.

`server`'s only way in is the committed public key (the workstation's
`~/.ssh/id_ed25519.pub`). Replace it if that key rotates; losing it with no
console access means booting the installer to get back in.

## Starting the session

SDDM's Qt6 greeter is what starts the session. There is nothing to type.

**Pick "Hyprland (uwsm-managed)"** in the greeter's session list. The list also
offers plain "Hyprland", and that one starts the compositor *without* UWSM:
`graphical-session.target` never comes up, so you get a bare compositor with no
shell, no polkit agent and no clipboard history. If that happens, log out and
pick the other one — plain Hyprland is also the fallback worth knowing about
when UWSM itself is what's broken.

Ctrl-Alt-F2 still gets a console login — the greeter only takes VT1.

The greeter is Catppuccin (rounded), chosen to sit with the Rosé Pine cursor and
the rounded windows. It does **not** follow the shell's colour scheme and cannot:
it runs before a session exists, so it will drift if the scheme changes.

## Status

Validated 2026-10-16 on the authoring machine (Ubuntu 24.04 WSL, Nix 2.35.3,
sandboxed builds):

- `nix flake check` passes, and `config.warnings` is empty on all three hosts.
- **All three system closures build** — initrd included, `tower` with the NVIDIA
  driver — and both home generations build. The `portable` and `server` builds
  run NixOS's `system.checks` as dependencies.
- The desktop shell is a **source build** (Quickshell, from Caelestia's own
  pinned revision); `nix flake update` moves it.
- The **rigup rig** builds: `nix build .#rigs.x86_64-linux.sunflake-rig.home`
  produces the activated rig tree (`RIG.md`, `docs/`, tools), and the
  `nixos-operations` riglet is byte-identical to its upstream original.
- **OpenCode v2.0.26 is on `tower` and `portable`**, wired to the rig: the
  entrypoint launches it with the rig manifest as `instructions`, `bash` allowed
  for exactly the rig's tools (with `git-setup` denying
  `git push`/`amend`/`reset`), and `mcp-nixos` pinned from nixpkgs as a local MCP
  server. Verified running from the built closure. It ships no credentials — the
  first run needs `opencode auth login`, or a local model. LSP is configured off,
  deliberately: see "LSP" below.
- **`ricebuddy` is on `tower` and `portable`**: the same harness, but inside a
  bubblewrap sandbox scoped to this repository. No host `$HOME`, no
  `sudo`/`su`/`doas`, the session bus and user systemd socket masked (so the
  keyring is unreachable), no git credentials (`git push` is denied by the rig's
  own rules), and `/nix/store` read-only — builds go through the host daemon. It
  runs the same rig plus the generic `sandbox` riglet from `buddybox` and this
  tree's `ricebuddy` riglet, so the agent is told the containment up front. The
  sandbox library is a flake input — `github:ineptalchemist/buddybox`, a private
  repository, so evaluating this flake needs an `access-tokens` entry for
  `github.com` in `nix.conf` — and this module is only the instantiation: it
  hands that library our `sandbox-rig`, this nixpkgs' `hyprctl` and the commit
  identity. The sandbox's state and a one-time copy of the host's credentials
  live in `~/.local/state/ricebuddy`. Verified on `portable` (2026-10-17): the host home invisible, `nix build`/`nix eval`
  through the daemon, the TUI under a real terminal, `hyprctl` reaching the
  running session, and no listener left behind.
- **Zen Browser is on `tower` and `portable`** (`home/browser.nix`), with a pinned
  uBlock Origin, Dark Reader, Vimium and Proton Pass, Betterfox and a Catppuccin
  Mocha theme, DuckDuckGo by default plus `@np`/`@no`/`@nw`/`@ng` aliases, and
  `mod + B` to launch it. It is **not in nixpkgs** (PR #363992 is unmerged), so it
  comes from a third-party flake input; `nix flake update zen-browser` is how it
  updates, since a store path cannot update itself.
- **The three Proton apps are on `tower` and `portable` as Flatpaks** — Mail
  (`me.proton.Mail`, Electron, Mail and Calendar), Pass (`me.proton.Pass`) and
  VPN (`com.protonvpn.www`, binary `protonvpn-app`) — declared in
  `modules/features/flatpak` because `nixos-26.05` does not carry their
  releases: at the 2026-10-15 pin it had Mail 1.13.0 against 1.14.0, Pass
  1.36.1 against 1.42.0 and VPN 4.15.3 against 4.18.7, and they update faster
  than a rebuild. They are Flathub **community** builds, not Flathub-verified;
  the VPN listing says outright that it is not an official Proton app. The
  system side stays in `modules/features/proton`: the NetworkManager OpenVPN
  plugin, which NM no longer ships, and `checkReversePath = "loose"`, without
  which the tunnel reports success and routes nothing. The VPN is the
  local-agent build, so there is no daemon to run, and the `networkmanager`
  group its kill-switch connection needs (NixOS's own NM module grants those
  polkit actions to that group) was already on both hosts. The browser extension
  stays pinned separately in `home/browser.nix`; it and the desktop app are
  separate releases.
- **Zen has run on `portable`** (2026-10-17), not merely built: the profile was
  created, and all four extensions are registered in `extensions.json` with
  `"active":true` and `"userDisabled":false` — so the packed, signed XPIs at the
  path Home Manager reads do load, and `autoDisableScopes = 0` does what it was
  added for. The run also showed the one file that is not ours once the browser
  starts: Firefox replaces `search.json.mozlz4` on every launch, which is why
  that option carries `force = true`.
- **The desktop layer is live on `portable`** (2026-10-18): the compositor's
  config is the `home/hypr/` tree — Caelestia's modules, GPL-3.0-only, with this
  repo's deviations marked — and each switch reloads Hyprland itself. Window
  borders, blur, shadow and rounding follow the shell's colour scheme; touchpad
  scrolling is smoothed; three- and four-finger swipes park and recall windows;
  and `qtengine` themes Qt apps from the next login (its environment lands in
  `environment.d`).
- **The wallpaper set is in the repository** (2026-10-22): four
  Ismail Inceoglu images under `wallpapers/`, linked into
  `~/Pictures/Wallpapers` by `home/wallpapers.nix` on both graphical hosts. A
  fresh home seeds Caelestia's current-wallpaper file with `eytamsa`; after
  that the CLI owns it. This is what keeps the launcher's two-card drawer and
  the shell's background reproducible across the reinstall.
- **The shell layer and the CLI toolbelt are in the tree** (2026-10-19; builds
  only, not yet run): fish, starship and direnv system-side on all three hosts
  (`modules/features/shell`, `home/shell.nix`), the terminal toolbelt in
  `modules/system/cli` (imported by core, so `server` carries it), and a
  shell-only `user@server` home configuration. Caelestia's CLI is the desktop's
  theming engine: the `theme` block in `home/caelestia.nix` drives the terminal
  palette, btop, fuzzel and the GTK/Qt colours, and `home/shell.nix` replays the
  saved palette at fish startup — which is what makes a **new** terminal follow
  the scheme, not just the ones open when it changed.
- **Flatpak is a declared second package manager on the desktop hosts**
  (2026-10-19; builds only, not yet run): `modules/features/flatpak` enables
  `services.flatpak` system-wide and imports `nix-flatpak` (pinned at v0.8.0)
  for the app list, the Flathub remote and the global overrides. The list holds
  the three Proton apps and starts from there — an app earns a place when
  nixpkgs has no package for it, or when it must track upstream releases;
  anything else stays a Nix package or a flake input. A weekly systemd timer
  updates the whole installation,
  including apps installed by hand; `uninstallUnmanaged` stays false so those
  survive a rebuild. Only `tower` and `portable` import it.
- **Only `portable` has booted.** Its hardware config is regenerated and the
  laptop runs this tree end to end; `tower` and `server` still carry placeholder
  hardware configs, so their first rebuilds are their real tests — including
  whether the shell appears at all, which depends on UWSM reaching
  `graphical-session.target`.

## Deferred

Blocked on something, roughly in the order they could be unblocked:

| item | why not yet |
| --- | --- |
| real per-machine hardware configs | needs the machine: `nixos-generate-config`. This is what blocks a boot. |
| per-host user config | `home/tower.nix` / `home/portable.nix` stay empty until something is genuinely machine-specific — monitor layout, most likely. |
| Intel VA-API on the laptop | one line, once the GPU is confirmed: `hardware.graphics.extraPackages`. |
| `qs` — the interactive region-picker screenshot | the shell's CLI calls Quickshell's binary, which lives inside the shell package's PATH. nixpkgs has 0.3.0 against the shell's 0.3.2, and 0.3.2 is not in the binary cache, so the fix costs a second nixpkgs *and* a source build for one keybind. `PRINT` works without it. |
| `gpu-screen-recorder` | only `caelestia record` needs it. |
| `ydotool` | the paste-latest-clipboard binding needs its daemon running as root. |

Chosen rather than blocked:

- **No auto-login** — the greeter asks for a password. Auto-login would mean
  physical access to the machine is a session. The root disk is LUKS-encrypted,
  so the powered-off disk is protected, but a mounted, logged-in session is not.
- **Secure Boot off**, rather than signing the bootloader with `lanzaboote`.
- **No swap, and no hibernation.** The laptop's firmware selects `s2idle`, which
  drains while the lid is shut, so the power layer switches it to real S3
  (`mem_sleep_default=deep`; verified to resume cleanly). Lid-close then costs
  almost nothing, and a ≥RAM swap file plus a hand-computed resume offset would
  buy only the battery-death case. The cost, stated plainly: if the battery dies
  in sleep, the session is gone.
- **Timezone still UTC** on all three hosts.
- **No password in Nix** — set with `passwd` at install time; `sops-nix` is the
  intended end state.
- **No configured editor** — core ships `vim` and `nano` as escape hatches, but
  nothing here is set up for editing (no neovim or helix); and `avahi`,
  `printing`, `thermald` and `fwupd` are all absent until something wants them.
  (`services.gvfs` and `services.tumbler` left that list when thunar arrived —
  `home/common.nix` and `modules/system/session`.)
- **Flatpak is a second package manager, by design** — for GUI apps nixpkgs lacks
  or carries badly, and apps that must keep themselves current. That state lives
  in `/var/lib/flatpak`, outside the Nix store: `nix.gc` never reclaims it, and a
  rollback converges *which* apps the declaration installs but cannot restore an
  app's previous **version**. `uninstallUnmanaged` stays false, so the declared
  list is a floor rather than the whole installation; a weekly timer updates
  everything, hand-installed apps included. Only the cursor theme crosses the
  sandbox boundary — the shell's GTK/Qt colours do not. The global override is
  Wayland-only; an app without Wayland support needs a per-app
  `Context.sockets = [ "x11" ]` override, and Pass already has one because its
  clipboard library asks for X11 even under Wayland.
- **No `patch`, `make`, `rsync` or `nixos-rebuild` inside the sandbox** — the
  toolbelt in `riglets/sandbox.nix` is deliberately short, and the sandbox cannot
  activate a system anyway: its check loop is `nix build` / `nix flake check`.
  Adding one is a line in that list.
- **No LSP servers**, although the rig is wired for them (`lspServersEnabled`
  is true on the entrypoint). OpenCode's own docs argue against enabling them —
  servers desync, use memory and slow the agent loop — and for a Nix repo
  `nix flake check` and `nix eval` are the authoritative diagnostics anyway.
  Enabling a pinned one is a small riglet:
  `config.lspServers.nixd = { command = pkgs.nixd; extensions = [ ".nix" ]; }`.
