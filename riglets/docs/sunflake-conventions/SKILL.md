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

The repository is normally at `~/Projects/sunflake`. If it is not there, ask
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
                           nix, cli, graphics, audio, bluetooth, fonts, session,
                           power
  attrs/<bundle>/          pure composition — imports only, never settings
  features/<app>/          one application plus the requirements it brings
                           (shell = fish + starship + direnv, all three hosts)
  hosts/<host>/            default.nix (the flake output) + configuration.nix
  checks/<name>/           flake checks for what a build cannot observe
home/                      standalone home-manager configs — NOT under modules/
  shell.nix                the user half of the shell layer, every host
  hypr/                    the compositor's Lua config tree → ~/.config/hypr/
  hypr-vars.lua hypr-user.lua   compositor overrides → ~/.config/caelestia/
  <host>.nix               per-host home config (tower, portable, server)
riglets/                   this rig's riglets
```

Layers build on each other: `core` (any host boots, toolbelt included) → the
shell layer (fish + starship + direnv, `server` too) → `graphical` (adds GPU,
sound, bluetooth, fonts, session) → `power` (laptops) → `features/hyprland` →
`home/caelestia`. Nothing below knows about anything above.

`features/flatpak` is the one deliberate exception to "the tree is the truth":
it declares Flatpak apps for the desktop hosts (`tower`, `portable`) through the
`nix-flatpak` flake input. Their state lives in `/var/lib/flatpak`, **not** in the
Nix store, so `nix.gc` never reclaims it and a rollback cannot restore an app's
previous version. Add an app by editing the `services.flatpak.packages` list in
`modules/features/flatpak/default.nix`, not `environment.systemPackages` — and
only when nixpkgs has no package for it or it must track upstream releases.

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
nix flake check         # systems, checks and packages — NOT homeConfigurations
nix build .#nixosConfigurations.<host>.config.system.build.toplevel
nix build .#homeConfigurations."user@<host>".activationPackage
```

The two build lines are the real test. The system one builds the closure and runs
NixOS's `system.checks`; the home one is the only thing that evaluates a home
configuration — `nix flake check` merely checks that the `homeConfigurations`
output is an attrset, so a broken `home/*.nix` passes it clean. The quoting on
that attribute is load-bearing: the name contains an `@`. `statix` and `deadnix`
are on PATH for linting.

**Prefer building to reasoning.** Every defect found in this repository so far — a
riglet that crashed on its first evaluation, a package attribute that does not
exist, a TOML array — was invisible to reading and obvious to the first build.

### Checking the compositor's Lua

`nix build .#checks.x86_64-linux.hypr-lua` — `nix flake check` runs it too —
parses every file, loads the whole tree against a stub `hl` (asserting the
overrides reached it), and drives the gesture actions with fake windows. Its
fixtures are `modules/checks/hypr-lua/_tests/` and encode this repo's deltas:
change an override or a gesture and the check follows. It is the one part of the
loop that validates behaviour a sandboxed agent cannot see.

`nix fmt` does not touch `.lua` — the tree keeps upstream's formatting. The
techniques, if you need them by hand:

- `luac -p` (Lua ≥ 5.4; Hyprland embeds 5.4) parses every file.
- Load the whole tree against a stub `hl`: a table whose `__index` and `__call`
  both return itself, with `config`/`gesture` recorded, and `dofile` the entry
  from a copy of the tree that also carries `~/.config/caelestia/hypr-*.lua`.
  That catches a missing require, a scheme key the CLI does not write, and a
  broken gesture action — the recorded actions can be called with fake windows
  and their dispatches asserted.
- On the machine, `hyprctl eval '<lua>'` runs Lua in the live config VM:
  `assert(hl.dsp.window.<name>)` probes a dispatcher without side effects, and
  `hyprctl getoption <key>` shows what a reload actually applied. Hyprland 0.55
  has **no minimize dispatcher** — parking on a special workspace is the idiom.

## The desktop layer

`~/.config/hypr/` is the repo's `home/hypr/` tree, linked recursively, with the
self-describing header in `home/hypr/hyprland.lua`. Exactly one file in it is not
Home Manager's:

| path | writer |
| --- | --- |
| `~/.config/hypr/{hyprland.lua,hyprland/**,utils/**,variables.lua,scheme/default.lua}` | Home Manager, from `home/hypr/` |
| `~/.config/hypr/scheme/current.lua` | the **caelestia CLI**, on every scheme change |
| `~/.config/hypr/.luarc.json` | the home-manager hyprland module |
| `~/.config/caelestia/{hypr-vars,hypr-user}.lua` | Home Manager, from `home/` |
| `~/.config/caelestia/shell.json` | Home Manager, from `programs.caelestia.settings` in `home/caelestia.nix`; `force`d, so a GUI save fails, by design |
| `~/.config/caelestia/cli.json` | Home Manager, from `programs.caelestia.cli.settings` in `home/caelestia.nix`; the CLI only ever reads it |
| `~/.config/caelestia/templates/*` | Home Manager (currently none); the CLI renders them to `~/.local/state/caelestia/theme/` |
| `~/.local/state/caelestia/{sequences.txt,scheme.json,theme/}` | the **caelestia CLI**, at runtime |
| `~/.config/{fuzzel/fuzzel.ini,btop/themes/caelestia.theme,gtk-3.0/*.css,gtk-4.0/*.css,qtengine/*,cava/config}` | the **caelestia CLI**, on every scheme change (`enableFuzzel`, `enableBtop`, `enableGtk`, `enableQt`, `enableCava` in cli.json) |

- **Never ship `scheme/current.lua` and never `force` it.** The CLI replaces the
  file at runtime; a store link there would be clobbered, then reverted by the
  next switch. The entry seeds it from the shipped default when missing.
- **Every `theme` toggle in cli.json defaults to `true` when the key is absent.**
  The CLI's `check()` is `cfg[key] if key in cfg else True`, so "leave it out"
  means "turn it on" — an application that is not installed still gets a config
  written and its `killall` signal sent. List every toggle explicitly, including
  the `false` ones. The same block is why a file in the CLI column above must
  never be a Home Manager symlink: `atomic_write` replaces it, and the swap
  surfaces as a clobber abort on the next switch.
- **The terminal palette only reaches a new terminal through fish.**
  `enableTerm` pushes OSC sequences into the `/dev/pts` that exist at the time
  and saves them at `~/.local/state/caelestia/sequences.txt`; the `cat` in
  `home/shell.nix`'s `interactiveShellInit` replays that file at every
  interactive shell start. Remove it and only the terminals open at the scheme
  change are re-tinted.
- **`caelestia scheme set` from outside the session writes the wrong file.**
  `is_lua_config()` asks Hyprland over its socket; without
  `HYPRLAND_INSTANCE_SIGNATURE` it answers false and `current.conf` is written
  instead of `current.lua`, silently doing nothing. The shell's own scheme
  picker runs in-session, so the normal path is fine — do not script scheme
  changes over SSH.
- **Change it in this order**: `hypr-vars.lua` (the dots' variables, shallow
  merged over `variables.lua`) → `hypr-user.lua` (what the variables do not
  expose) → a `-- sunflake delta:` marked edit to the ported file. The ported
  files come from `github.com/caelestia-dots/caelestia` (GPL-3.0-only, synced at
  `639dd6e`); kept close to verbatim so a re-sync is mostly copying.
- **Do not run `caelestia install`/`update`** — Arch installers that copy over
  `~/.config/`, Home Manager's links included (`install --help` even clones the
  dots repo as a side effect). The subcommands that only write
  `~/.local/state/caelestia/` — `scheme`, `wallpaper`, `screenshot`, `clipboard`,
  `emoji` — are the usable ones.
- **`qs` is not on the user's PATH**, so `caelestia shell`/`toggle`/`resizer` do
  not work here; the shell restarts through its systemd unit instead.
- **Qt apps** follow the scheme through `qtengine`. The plugin is in no Qt app's
  closure, so `QT_PLUGIN_PATH` names it, and that variable lives in
  `systemd.user.sessionVariables` (`environment.d`) — `home.sessionVariables`
  only reaches login shells. nixpkgs' Qt wrappers append to an inherited
  `QT_PLUGIN_PATH`, which is why a session variable suffices. Papirus folder
  recolouring cannot work (read-only store) and the CLI skips it.

A switch reloads Hyprland itself: the tree's `onChange` runs
`hyprctl -i <instance> reload config-only` for every instance. The comparison is
per entry and the entry is the whole directory, so it fires on every switch —
which is also what picks up a `current.lua` the CLI rewrote.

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
- **`home.sessionVariables` only reaches login shells.** A GUI app or a session
  service never reads them; what those need — Qt plugin paths, portal
  environment — goes in `systemd.user.sessionVariables`, which writes
  `environment.d` and is read by the user manager at login.
- **A path with two writers fails late.** Before owning one, check who else
  writes it. `hyprland.lua` is generated by the home-manager hyprland module
  only while `systemd.enable`, `settings`, `extraConfig` or `plugins` are
  non-empty — they are all empty here, which is how `home/hypr/` can own that
  file. The other writers in this tree are the caelestia CLI
  (`scheme/current.lua`) and the shell's settings GUI (`shell.json`). The
  failure surfaces on the next reload or switch, not at evaluation.
- **A Caelestia setting the shell does not know is accepted by Nix and ignored
  at runtime.** `programs.caelestia.settings` is `attrsOf anything`, so a typo
  or an invented key evaluates and switches cleanly; the shell logs
  `Unknown option <path>`, quarantines it, and changes nothing. Lists are the
  same shape of trap: they replace, so a partial `bar.statusIcons` drops the
  icons it does not name. `sunflake-hyprland` has the map and the schema
  pointers.
- **Only `portable` has booted.** Its hardware config is regenerated and the
  laptop runs this tree; `tower` and `server` still carry the placeholder, so on
  those two runtime behaviour is unverified. Where a live machine exists, prefer
  checking it (`hyprctl`, `journalctl`, `systemctl --user`) to reasoning.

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

## Committing

The rig denies `git push`, `git pull`, `git reset` and `git commit --amend`:
commits are local, authored as the agent identity (`rigup.toml`'s
`agent.identity`), and the human pushes. Write the message for the human, then
stop — retrying the push is a dead end.
