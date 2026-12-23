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
rigup.toml                    the host rig: extends ricebuddy's `nixos-rig`
docs/                         reference docs (install, partitioning, boot-prompt, srt, backup)
plan/                         working notes and plans, indexed in plan/README.md
wallpapers/                   the source images installed into ~/Pictures
modules/
  systems.nix                 which platforms flake-parts evaluates
  formatter.nix               what `nix fmt` runs
  home-manager.nix            instantiates home/ as flake.homeConfigurations
  _buddies.nix                one registry for the sandboxed buddies
  system/                     everything shared, one concern per directory
    core/                     umbrella module every host imports
    boot/ hardware/ locale/ network/ nix/     the bootable baseline
    cli/                                      the terminal toolbelt every host carries
    memory/                                   zram compressed swap
    logind/                                   lid, power key and idle ownership
    maintenance/                              SMART health checks and journal bounds
    graphics/ audio/ bluetooth/ fonts/        a machine with a display…
    session/                                  …and the session it runs
    power/                                    battery + backlight (laptops only)
  attrs/                      bundles: pure composition, no settings of their own
    graphical/                graphics + audio + bluetooth + fonts + session
  features/                   an application plus the requirements it brings
    sddm/                     display manager (SDDM's Qt6 greeter)
    shell/                    fish + starship + direnv (all four machine hosts)
    hyprland/                 the compositor (its user config: home/hyprland.nix)
    opencode/                 the harness, launched with the rig as context
    rebuild/                  `rebuild` — the two switches, plus launcher entries
    auth/                     `sunflake-auth` — the GitHub token Nix uses for the flake inputs
    buddy/                    the `buddy` account, shared workspace, and the three `<name>` launchers
    ricebuddy/                the three `<name>-sandbox` launchers (buddybox)
    rootbuddy/                the user-space break-glass `rootbuddy` command, snapshots and sudo askpass
    proton/                   the Proton VPN's system side (NM plugin, rp_filter)
    flatpak/                  declared Flatpak apps + weekly auto-update (desktop hosts)
  hosts/<host>/
    default.nix               the `flake.nixosConfigurations.<host>` output
    configuration.nix         host-specific NixOS module
    _hardware-configuration.nix   real on portable and tower-amd-plain; stubs on the rest
  installer-manifest.nix      the data manifest the installer repo reads
                              (`flake.installer`: hosts + repos)
  checks/                     flake checks for what a plain build does not reach
    hypr-lua/                 parses and loads the compositor's tree, drives the gestures
    rig/                      builds the agent rig; `rigs` is a top-level output
                              Nix's own flake check skips
home/                         standalone home-manager configs (NOT under modules/)
  desktop.nix  full.nix  editor.nix  hyprsunset.nix  shell.nix  wallpapers.nix
  hyprland.nix  caelestia.nix  browser.nix  bonsai.nix  cognee.nix
  tower-amd.nix  tower-nvidia.nix  portable.nix  server.nix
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

`docs/` holds the long-form reference docs (`install.md`, `partitioning.md`,
`boot-prompt.md`, `srt.md`, `backup.md`); `plan/` holds the working notes that
used to live outside the repository. [`plan/README.md`](plan/README.md) is the
index, with a status per note and the list of things that are deliberately *not*
in Git (keys, tokens, browser profiles). Read it before rediscovering a result.

Open work is tracked as GitHub issues on the
[sunflake project board](https://github.com/users/ineptalchemist/projects/2);
the issues link back to the notes, and the plan index keeps the status rows.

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
    fonts, XDG session plumbing. Both towers and `portable`.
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
| `tower-amd` | desktop | AMD graphics; hardware config generated during installation |
| `tower-nvidia` | desktop | NVIDIA RTX 3070 Ti, open kernel modules |
| `portable` | laptop | LG Gram; the only host importing `power` |
| `server` | headless | `core` + shell layer; no graphical layer |

All hosts assume UEFI (systemd-boot) and a single normal account named `user`.
The installer is its own repository
([`ineptalchemist/sunflake-installer`](https://github.com/ineptalchemist/sunflake-installer)):
it is a build-only install medium, not a machine, built from this flake as an
input — see "First install on a machine" below.

## Working on this tree

```sh
nix fmt                # format every .nix file (nixfmt, RFC 166 style)
nix fmt -- --ci        # the same, but exit non-zero if anything is unformatted
nix flake check        # systems, checks and packages — including the agent rig
                       # (checks.sunflake-rig); home configs are NOT evaluated

# Home configs are only evaluated by building one:
nix build .#homeConfigurations."user@<host>-desktop".activationPackage  # base desktop
nix build .#homeConfigurations."user@<host>".activationPackage          # full suite
```

Every graphical host has two home profiles: `user@<host>-desktop` is the
Hyprland + Caelestia desktop with its everyday utilities, and the fuller
`user@<host>` adds the browser, editors, office/media apps and the agent stack
(Hermes, Albedo, Bonsai, Cognee). The installer prebuilds only the desktop
profile; `rebuild home` switches the same home-manager profile to the full one
when wanted.

`nixos-generate-config` output does not match this style — it writes
single-line argument sets and lists — so run `nix fmt` after regenerating a
hardware configuration, or the tree sits dirty for no reason.

## First install on a machine

`nixos-rebuild` (below) needs a machine already running NixOS. A first install
boots the installer ISO built from the installer repo,
[`ineptalchemist/sunflake-installer`](https://github.com/ineptalchemist/sunflake-installer).
[`docs/install.md`](docs/install.md) is the full runbook.

1. **Build the installer.** In a clone of the installer repo (or with
   `nix build github:ineptalchemist/sunflake-installer#installerIso`), build a
   minimal live ISO carrying this tree at `/iso/sunflake`, the five flake
   inputs at `/iso/repos/*`, `disko`, and `sunflake-install`. It carries no
   pre-built system. Write it with `dd`; sunflake changes reach the stick only
   after they are pushed and `nix flake update sunflake` has run in the
   installer repo, because the payload is the *locked* sunflake tree.
2. **Automatic path (`tower-amd`, first; or `tower-nvidia`).** The ISO starts `sunflake-install` on tty1, a
   terminal UI: connect the network on its first screen, answer the questions
   (disk, two LUKS passphrases, the `root` and `user` passwords), and it runs
   the manual steps below — including regenerating the selected tower's hardware config
   on the machine, staging the passwords for the first boot, and building the
   base desktop Home Manager generation (`user@<host>-desktop`) into the target
   store. First boot applies the passwords and activates that prebuilt desktop
   before SDDM, so the first login gets the Hyprland + Caelestia desktop with
   its everyday utilities, with no network or `rebuild home` needed. The
   heavier app/agent suite stays on the full `user@<host>` profile: run
   `rebuild home` later to switch to it (it needs the GitHub token and network
   first). The install builds from the sources on the stick and needs a
   network. Run `nix build .#installerTests.smoke` (needs KVM, in the installer
   repo) before writing the stick.
3. **Manual path (`portable`, or a stopped install).** Run `disko` against the
   target, then `nixos-install --flake /iso/sunflake#portable` with the five
   `--override-input` paths. The install builds from the sources on the stick
   and needs a network for the public packages.
4. **First boot (manual path).** After `nixos-install`, while `/mnt` is still mounted, restore
   the host's sops age key to `/mnt/var/lib/sops-nix/key.txt` (`0600 root`).
   Then log in with the passwords you set in `secrets/portable.yaml`;
   `portable`'s `user` and `root` hashes are supplied by sops-nix, not
   `passwd`. Finish with
   `rebuild home`. Secure Boot stays off; the system boots through plain
   systemd-boot.

The exact commands are in [`docs/install.md`](docs/install.md).

Every host declares the account as `user`. If the installer created a different
name, change it everywhere it is named — the host's `configuration.nix`,
   `home/<host>.nix` (the desktops, laptop and server each have one), and the matching
`"<user>@<host>"` / `"<user>@<host>-desktop"` keys in
`modules/home-manager.nix` — or the machine ends up with two accounts.

The storage layout is [`docs/partitioning.md`](docs/partitioning.md); the LUKS
boot prompt's policy is [`docs/boot-prompt.md`](docs/boot-prompt.md).

## Building and deploying

```sh
sudo nixos-rebuild dry-build --flake .#<host>
sudo nixos-rebuild switch   --flake .#<host>

# user config on any host, no rebuild needed:
nix run .#home-manager -- switch --flake .#user@<host>
```

On all four machine hosts, `rebuild` (`modules/features/rebuild`) wraps both switches.
It resolves the checkout at runtime — `SUNFLAKE_DIR`, else a run from inside the
repo, else `/srv/buddy/ricebuddy/repositories/sunflake` (the canonical portable
checkout, when present), else `~/Projects/sunflake` — so it works from any
directory:

```sh
rebuild          # usage
rebuild sys      # sudo nixos-rebuild switch
rebuild home     # home-manager switch
rebuild all      # system, then home
rebuild check    # nix flake check
rebuild pin NAME # keep the running build as a boot-menu profile
rebuild unpin NAME
```

The normal system profile keeps the last 10 generations
(`boot.loader.systemd-boot.configurationLimit`). A pin is a separate system
profile with one generation, so it is not part of that cycle and is shown in
the boot menu as `[pinned-NAME]`. Pins are current generations of their own
profiles, so the weekly GC keeps them. Each pin costs about 55 MiB in `/boot`;
check `df -h /boot` before making several.

The same actions are launcher entries on the graphical hosts, each opening a
terminal for the sudo prompt.

`sunflake-auth` (`modules/features/auth`) repairs the GitHub token Nix uses for
the flake inputs (`buddybox`, `ricebuddy`, `codebuddy`, `notebuddy`,
`rootbuddy`; all five are public now, the token avoids GitHub's unauthenticated
rate limits). It writes the token into both `~/.config/nix/nix.conf` and
`/root/.config/nix/nix.conf` (0600), preferring the read-only fine-grained PAT
stored in `secrets/portable.yaml`. Run it when a rebuild cannot fetch an input —
a rotated `gh auth login` or an expired PAT — and with
`GITHUB_NIX_TOKEN=<pat> sunflake-auth` when the PAT itself is reissued.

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
.#homeConfigurations."user@<host>".activationPackage` (or the
`user@<host>-desktop` profile the installer stages) — `nix flake check` does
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

The greeter is sddm-astronaut, recoloured to Catppuccin Macchiato with a rosewater
accent and set over one of the committed wallpapers, so it sits with the Rosé Pine
cursor and the rounded windows. It does **not** follow the shell's colour scheme
and cannot: it runs before a session exists, so it will drift if the scheme changes.

## Contributing, security and licence

Code and docs are MIT-licensed ([`LICENSE`](LICENSE)); the wallpapers are
personal copies outside that licence
([`wallpapers/README.md`](wallpapers/README.md)). See
[`CONTRIBUTING.md`](CONTRIBUTING.md) for the workflow and checks, and
[`SECURITY.md`](SECURITY.md) for reporting a vulnerability privately.
Participation follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## Status

Validated 2026-10-16 on the authoring machine (Ubuntu 24.04 WSL, Nix 2.35.3,
sandboxed builds):

- `nix flake check` passes, and `config.warnings` is empty on all four machine hosts.
- **All four system closures build** — initrd included, `tower-nvidia` with the NVIDIA
  driver — and both home generations build. The `portable` and `server` builds
  run NixOS's `system.checks` as dependencies.
- The desktop shell is a **source build** (Quickshell, from Caelestia's own
  pinned revision); `nix flake update` moves it.
- The **rigup rig** builds: `nix build .#rigs.x86_64-linux.sunflake-rig.home`
  produces the activated rig tree (`RIG.md`, `docs/`, tools), and the
  `nixos-operations` riglet is byte-identical to its upstream original. Since
  2026-10-29 `nix flake check` builds it too, as `checks.sunflake-rig` —
  flake-parts registers `rigs` as a top-level output, so Nix's own check
  skipped it and a rig that no longer evaluated passed the loop clean. It
  builds the manifest; it does not parse prose, so a dead link inside a doc
  still passes.
- **OpenCode v2.0.26 is on both towers and `portable`**, wired to the rig: the
  entrypoint launches it with the rig manifest as `instructions`, `bash` allowed
  for exactly the rig's tools (with `git-setup` denying
  `git push`/`amend`/`reset`), and `mcp-nixos` pinned from nixpkgs as a local MCP
  server. Verified running from the built closure. It ships no credentials — the
  first run needs `opencode auth login`, or a local model. LSP is configured off,
  deliberately: see "LSP" below.
- **The three buddies are on both towers and `portable`**: `ricebuddy` (NixOS),
  `codebuddy` (coding) and `notebuddy` (notes/research), each in a bubblewrap
  sandbox from the private `buddybox` library, with its own rig from its own
  repository. No host `$HOME`, no `sudo`/`su`/`doas`, the session bus and user
  systemd socket masked (the keyring is unreachable), no git credentials, no
  OpenCode credentials — a sandbox logs in itself and the login stays in its own
  home. `/nix/store` is read-only, and builds go through the host daemon. They
  share one `buddy` UID and a workspace under `/srv/buddy`: `shared/`
  (inbox/outbox, `common`, `tmp`, `troubleshooting`, per-buddy drops), `notes/`,
  and per-buddy state. The `<name>` commands open the `machinectl` session;
  `<name>-sandbox` runs the rig. The shared dirs use group ACLs and the human
  joins `buddies`. Verified by the build and the three argv checks; the
  three-buddy runtime is untested.
- **rootbuddy is the user-space break-glass agent on `portable`**: it runs as
  `user`, outside the sandbox, for the user-session work the sandboxed buddies
  cannot reach — GUI and compositor, user systemd, `~/.config`, browser/app
  data. It takes `/home` and `/srv` snapper snapshots before launch, then asks
  for your password at launch and enters a resource-limited **system scope**
  with a default-deny network filter; only a user-level, domain-allowlisting
  proxy on loopback is reachable. A failed snapshot aborts the launch;
  `ROOTBUDDY_NO_SNAPSHOT=1` is the explicit human override. The proxy allowlist
  is root-owned at `/etc/rootbuddy/proxy.allow`; add a domain with sudo and
  restart the proxy. The scope also gets a filtered session bus: user systemd
  uses its private socket and notifications are allowed, but Secret Service and
  the broad desktop portal are not on the bus. Keyring-backed password-manager
  unlocks may fail inside rootbuddy; your normal session and password managers
  launched outside are unaffected. The keyring filter is only for rootbuddy's
  scoped process tree; same-uid `/proc`, user services, compositor/portal
  launches and the human no-scope path remain outside it. It covers the GNOME
  Keyring service and its control/files, not file-based secrets: `~/.ssh`,
  `~/.gnupg`, Nix/gh/git credentials, browser profiles and the host OpenCode
  state are still readable as the user. The network and D-Bus proxies start
  with rootbuddy and stop when the last rootbuddy session exits; a concurrent
  session keeps them alive.
  The rig pre-allows only read-only tools, and every privileged command asks
  for your password in a zenity dialog. Its OpenCode state is under
  `~/.local/{share,state,cache}/rootbuddy`, so it does not share the host
  agent's service or sessions. It opens in `/home/user`; the sunflake checkout
  is a `cd` away when a repair needs it. It is not an isolation boundary: the SKILL
  policy, the snapshots, and the password prompts are the limits. The Nix
  daemon, the browser/user services, the model provider and allowed domains
  are outside the network filter.
- **Zen Browser is on both towers and `portable`** (`home/browser.nix`), with a pinned
  uBlock Origin, Dark Reader, Vimium and Proton Pass, Betterfox and a Catppuccin
  Mocha theme, DuckDuckGo by default plus `@np`/`@no`/`@nw`/`@ng` aliases, and
  `mod + B` to launch it. It is **not in nixpkgs** (PR #363992 is unmerged), so it
  comes from a third-party flake input; `nix flake update zen-browser` is how it
  updates, since a store path cannot update itself.
- **The three Proton apps are on both towers and `portable` as Flatpaks** — Mail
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
  scrolling is smoothed; three-finger swipes park and recall windows, a double
  three-finger tap closes the active one (a single tap is still a middle click),
  a four-finger swipe up fullscreens it and down brings it back, and pinch does
  nothing;
  and `qtengine` themes Qt apps from the next login (its environment lands in
  `environment.d`).
- **The wallpaper set is in the repository** (2026-10-22): four
  Ismail Inceoglu images under `wallpapers/`, linked into
  `~/Pictures/Wallpapers` by `home/wallpapers.nix` on both graphical hosts. A
  fresh home seeds Caelestia's current-wallpaper file with `eytamsa`; after
  that the CLI owns it. This is what keeps the launcher's two-card drawer and
  the shell's background reproducible across the reinstall.
- **The shell layer and the CLI toolbelt are in the tree** (2026-10-19; builds
  only, not yet run): fish, starship and direnv system-side on all four machine hosts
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
  the Proton apps, Bazaar, Flatseal, Signal, Element, Obsidian and TIDAL Hi-Fi
  — an app earns a place when nixpkgs has no package for it, carries it badly,
  or when it must track upstream releases;
  anything else stays a Nix package or a flake input. A weekly systemd timer
  updates the whole installation,
  including apps installed by hand; `uninstallUnmanaged` stays false so those
  survive a rebuild. Only the two towers and `portable` import it.
- **Warehouse and Bazaar are the Flatpak GUI** (2026-10-29): Warehouse is the
  native manager — installed apps, versions and rollbacks, pins, user data and
  leftovers, remotes — while Bazaar is the Flathub-first storefront, declared
  as a Flatpak so it tracks upstream (the native pin was 0.7.15; Flathub is
  current). The declared apps stay the tree's floor: a GUI
  uninstall is reconciled at the next activation, and the weekly timer owns
  updates. Bazaar's exported desktop entry still owns the `appstream:` and
  `flatpak+https:` schemes; Warehouse owns local `.flatpakref` files.
- **Desktop defaults and utilities** (2026-10-29): default file handlers are
  derived from the packages themselves (`xdg.mimeApps`: Thunar for
  directories, Loupe for images, mpv for audio/video, File Roller for
  archives, and explicit Zathura handlers for PDFs, EPUBs and comics),
  `xdg.userDirs` creates the standard folders on activation, `xdg-utils` is on
  the user PATH, Caelestia's default apps are named explicitly (pwvucontrol,
  mpv, thunar), and the
  region-screenshot and clipboard-delete binds are wired (`SUPER+SHIFT+S`,
  `SUPER+SHIFT+ALT+S`, `SUPER+ALT+V`). Thunar carries
  `thunar-archive-plugin`, so its context menu extracts and creates archives
  through File Roller; GNOME Disks covers formatting, writing the installer ISO,
  SMART and benchmarks through the existing udisks2/polkit services. mpv is
  wrapped with `mpvScripts.mpris`, so the shell's media widget and the hardware
  media keys see it, and Yazi gets `compress.yazi` for creating archives while
  extraction and preview stay built in. The unused `satty` package is gone:
  the CLI annotates with swappy.
- **Nix browsing is two tools** (2026-10-30): `nix-search-tv` plus the `ns`
  fzf wrapper (the package's own `nixpkgs.sh`) searches nixpkgs, NixOS options,
  Home Manager and Noogle; `nix-inspect -p .` browses the *merged* config tree
  of this checkout, which is the question the index search cannot answer. The
  Zen aliases (`@np`, `@no`, `@nw`, `@ng`) remain the no-terminal path.
- **Screen recording is wired** (2026-10-29): `modules/features/recording`
  enables `programs.gpu-screen-recorder` for the setcap `gsr-kms-server`; the
  CLI's gpu-screen-recorder follows this tree's nixpkgs, so it matches the
  server, and `CTRL+ALT+R`, `SUPER+ALT+R` and `SUPER+SHIFT+ALT+R` call
  `caelestia record` (plain, with sound, region). `wf-recorder` remains a
  manual fallback.
- **Hyprsunset is the blue-light filter** (2026-10-29): `home/hyprsunset.nix`
  runs the daemon on `graphical-session.target`, and
  `home/hypr/hyprsunset.conf` defines a neutral profile from 07:00 and 4000 K
  from 20:00 — local time, which is currently UTC. Temporary overrides are the
  `hyprctl hyprsunset …` commands listed in that file.
- **Zed is the GUI editor** (2026-10-29): `home/editor.nix` installs it with
  the Caelestia theme (`enableZed` in `home/caelestia.nix`), AI disabled,
  telemetry off, Rubik and JetBrains Mono, and the Nix and Lua extensions.
  Text and code MIME types — plain text, Nix, Lua, JSON, TOML, YAML and
  Markdown — now open Zed instead of the browser. It is installed, not
  `EDITOR`: `defaultEditor` stays false so `git commit` remains a terminal
  prompt. The first launch downloads the two extensions from Zed's registry.
- **The P0 fill-out is in the tree** (2026-10-30): firmware and hardware health
  (`services.fwupd` on every host, Bolt and thermald on `portable`,
  `smartmontools`, `nvme-cli` and `inxi` in the CLI), CJK fonts,
  `libqalculate` for Caelestia's calculator, an idle policy that names
  `suspend` instead of the hibernation fallback, Flatseal plus a weekly
  **user** Flatpak update timer, `pika-backup` and `restic`, and
  `intel-media-driver` on `portable` for VA-API. The scheduled restic target is
  deliberately still open: [`docs/backup.md`](docs/backup.md) records the
  options and the restore test.
- **The P1 daily apps are on both towers and `portable`** (2026-10-30): Signal,
  Element, Obsidian and TIDAL Hi-Fi as Flatpaks, with Mission Center native.
  Signal and Element have X11 exceptions because their Electron wrappers need
  them; Obsidian and TIDAL stay Wayland-first with a fallback. Obsidian's
  Flathub manifest grants the whole home directory, so Flatseal is the place to
  narrow it. Office is native **LibreOffice**, not a Flatpak, with Writer, Calc
  and Impress handlers wired explicitly; the lighter alternatives remain a
  catalog decision.
- **The power and maintenance audit is in the tree** (2026-11-02): UPower powers
  off at 5 % (critical 10 %, low 20 %), `portable` stops charging at 80 %, lid
  close on AC keeps running while closing on battery still suspends, the power
  button suspends on `portable` (and still powers off elsewhere), Caelestia
  stops suspending while charging but still locks and blanks the screen, logind
  leaves idle actions to Caelestia, `smartd` monitors disk health, journald is
  capped at 1 GiB, the store gets a weekly optimiser pass, and Home Manager
  generations expire after 30 days. The off-machine restic target is still the
  open item.
- **zram and pinned builds are in the tree** (2026-11-02): zram compressed swap
  is enabled on every host at 50 % of RAM with zstd, giving agents and virtual
  machines a memory cushion without disk I/O. `rebuild pin [NAME] [SOURCE]`
  keeps the running system — or a generation link passed as `SOURCE` — as a
  one-generation system profile in the boot menu, and `rebuild unpin NAME`
  removes it. Normal builds remain capped at the last ten by
  `configurationLimit`.
- **The btrfs storage layout and the shared buddy workspace are in the tree**
  (2026-10-23; the layout was applied to `portable` on 2026-10-26): disko owns
  `portable`'s disk (`@`/`@nix`/`@home`/`@agents`, plus a separate vault on
  `/data`), snapper covers `/home` and `/srv`, and one `buddy` uid runs the
  three sandboxed rigs from `/srv/buddy`. The installer ISO was split out on
  2026-12-21 into
  [`ineptalchemist/sunflake-installer`](https://github.com/ineptalchemist/sunflake-installer);
  its ISO carries this repo (locked) at `/iso/sunflake` and the flake inputs at
  `/iso/repos/*`, and the install is a normal `nixos-install --flake` built
  from those sources. [`docs/install.md`](docs/install.md) is the reinstall
  runbook.
- **`portable` and `tower-amd-plain` have booted.** Both run the btrfs/disko
  layout with real hardware configs. `portable` was reinstalled from the minimal
  ISO on 2026-10-26 with plain systemd-boot (no Lanzaboote); `tower-amd-plain`
  runs the unencrypted (no LUKS/vault) layout on the AMD tower. `tower-amd`,
  `tower-nvidia` and `server` still carry placeholder hardware configs, so their
  first rebuilds are their real tests — including whether the shell appears at
  all, which depends on UWSM reaching `graphical-session.target`.

## Deferred

Blocked on something, roughly in the order they could be unblocked:

| item | why not yet |
| --- | --- |
| real per-machine hardware configs | `portable` and `tower-amd-plain` are real; `tower-amd`, `tower-nvidia` and `server` still carry hand-written stubs. Needs those machines. |
| per-host user config | `home/tower-amd.nix`, `home/tower-nvidia.nix` and `home/portable.nix` stay empty until something is genuinely machine-specific — monitor layout, most likely. |
| off-machine backup target | `pika-backup` and `restic` are installed; the schedule needs a destination and a restic password in sops — see [`docs/backup.md`](docs/backup.md). |
| `ydotool` | the paste-latest-clipboard binding needs its daemon running as root. |

Chosen rather than blocked:

- **No auto-login** — the greeter asks for a password. Auto-login would mean
  physical access to the machine is a session. The root disk is LUKS-encrypted,
  so the powered-off disk is protected, but a mounted, logged-in session is not.
- **Secure Boot off, deliberately.** The installer ISO and the installed
  systemd-boot are unsigned. Lanzaboote was tried and removed on 2026-10-26 after
  it repeatedly blocked recovery; the module is kept under
  `modules/features/secureboot/` for a later attempt.
- **No swap, and no hibernation.** The laptop's firmware selects `s2idle`, which
  drains while the lid is shut, so the power layer switches it to real S3
  (`mem_sleep_default=deep`; verified to resume cleanly). Lid-close then costs
  almost nothing, and a ≥RAM swap file plus a hand-computed resume offset would
  buy only the battery-death case. The cost, stated plainly: if the battery dies
  in sleep, the session is gone.
- **Dynamic timezone on the desktop hosts; UTC on `server`.** `modules/system/session`
  enables `services.automatic-timezoned` (GeoClue2 + `systemd-timedated`) so
   `portable` and both towers track local time for the bar clock and `hyprsunset`;
  `server` does not import `session` and stays on fixed UTC.
- **No plaintext password in Nix** — `portable`'s `user` and `root` password
  hashes live in `secrets/portable.yaml`, encrypted with sops-nix; the host age
  key is on root at `/var/lib/sops-nix/key.txt` and the admin key is outside the
  repo. `users.mutableUsers = false` makes that file the source of truth, so
  `passwd` no longer changes either password. The towers and `server` still use the
  install-time password (`passwd user`) until they are moved over. The old
  `firstboot` module is unused; sops-nix replaced it on `portable`.
- **No terminal editor setup** — the GUI editor is Zed (`home/editor.nix`);
  core still ships `vim` and `nano` as escape hatches, and there is no neovim
  or helix configuration. `printing` is still absent until
  something wants it; `fwupd` and `thermald` arrived with the P0 fill-out, and
  `avahi` (`nssmdns4`) + `systemd-resolved` arrived with the baseline review.
  (`services.gvfs` and `services.tumbler` left that list when thunar arrived —
  `home/desktop.nix` and `modules/system/session`.)
- **Flatpak is a second package manager, by design** — for GUI apps nixpkgs lacks
  or carries badly, and apps that must keep themselves current. That state lives
  in `/var/lib/flatpak`, outside the Nix store: `nix.gc` never reclaims it, and a
  rollback converges *which* apps the declaration installs but cannot restore an
  app's previous **version**. `uninstallUnmanaged` stays false, so the declared
  list is a floor rather than the whole installation; a weekly system timer
  updates the system installation and a user timer updates user-installed apps.
  Only the cursor theme crosses the
  sandbox boundary — the shell's GTK/Qt colours do not. The global override is
  Wayland-only; an app without Wayland support needs a per-app
  `Context.sockets = [ "x11" ]` override. Pass, Signal and Element already have
  one: Pass for arboard, and the two Electron apps for their wrappers.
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
