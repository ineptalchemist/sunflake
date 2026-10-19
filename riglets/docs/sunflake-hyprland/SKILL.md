---
name: sunflake-hyprland
description: A map of Hyprland's Lua config tree — which file owns which setting, ours versus the Caelestia dots'. Read before editing home/hypr/.
---

# The compositor's config, file by file

Hyprland's config here is **Lua in its own directory tree**, `home/hypr/`, deployed
to `~/.config/hypr/`. It is *not* a `settings`/`extraConfig` block in Nix —
`home/hyprland.nix` explains the wiring and deliberately sets neither option,
so nothing fights over the file.

This is a **map**. The rules — who owns `~/.config/hypr/`, the order a change
belongs in, the `hypr-lua` check, the traps that do not error — are in
`sunflake-conventions`. Read those there, not here.

## Ours vs. theirs

Every file in `home/hypr/` is one of two things:

- **Ours** — `hyprland.lua` (the entry) is sunflake's.
- **The dots'** — ported verbatim from `github.com/caelestia-dots/caelestia`
  (GPL-3.0-only), synced at `639dd6e`. Every deviation is marked with a
  `-- sunflake delta:` comment. There is exactly one marked delta today, in
  `hyprland/gestures.lua`.

Keeping the ported files near-verbatim is what makes an upstream re-sync mostly
copying. So: **do not "tidy" a ported file.** Change it in
`hypr-vars.lua` or `hypr-user.lua` instead; only edit a ported file when the
dots expose no way to say what you want, and mark it.

## The entry: `hypr/hyprland.lua`

Loads in this order, and the order matters:

1. Seeds `scheme/current.lua` from `scheme/default.lua` if missing (the CLI
   owns that file; on a fresh machine it doesn't exist yet).
2. Requires `variables`, shallow-merges `hypr-vars.lua` over it.
3. Requires each `hyprland/*.lua` module — env, general, decoration, group,
   misc, input, animations, gestures.
4. `hl.monitor(...)` — one output, preferred mode. Multi-monitor adds one call each.
5. The Caelestia layer/window rules, then all the keybinds.
6. Requires `hypr-user` **last** — upstream's intent, so it overrides anything.

Nothing is autostarted: the session's services are systemd user units that UWSM brings up.

## The modules

Each is a `hl.config({ <section> = {...} })` call reading `vars`. Find your
setting by the section name, not the file name:

| file | `hl.config` section | what lives there |
| --- | --- | --- |
| `hyprland/general.lua` | `general` | layout, gaps in/out, border size, focus behaviour |
| `hyprland/decoration.lua` | `decoration` | rounding, blur, shadows, borders, active/inactive colours |
| `hyprland/input.lua` | `input` | keyboard layout, repeat rate, touchpad, `emulate_discrete_scroll` |
| `hyprland/animations.lua` | `animations` | on/off, plus the bezier curves named `standard`/`emphasized*` |
| `hyprland/gestures.lua` | `gestures` | touchpad swipes; **has the sunflake delta** |
| `hyprland/env.lua` | — (`hl.env`) | `QT_*`, `GDK_BACKEND`, `XCURSOR_*` — what GUI apps see |
| `hyprland/misc.lua` | `misc` | resize/drag animation, logo, DPMS, lock restore, background |
| `hyprland/group.lua` | `group` | grouped-window borders and groupbar |

`utils/functions.lua` is a helper library (`wsaction` and friends) the gestures
call; `utils/json.lua` is vendored rxi json.lua. Neither is a place to make
settings changes.

## Where a change belongs

Two questions, in order:

1. **Is it a variable the dots expose?** → `home/hypr-vars.lua`. That table is
   shallow-merged over `hypr/variables.lua`, so a key named there replaces the
   whole default. `variables.lua` itself is the dots' — read it to find the key
   name, don't edit it.
2. **Not a variable?** → `home/hypr-user.lua`, which the entry requires last so
   it can override anything. That is where touchpad scrolling and window
   transparency live.

Neither file exists under `home/hypr/` — both deploy to `~/.config/caelestia/`,
beside the CLI's own config, because that is where the entry looks for them.

## Keybinds

All in `hyprland.lua`, near the bottom, `mod = "SUPER"`. The `caelestia:*` names
are the **shell's** global shortcuts — its key names are ours, the shortcut names
are upstream's.

A bind runs in the user's environment, not the shell's wrapped PATH, so whatever
it launches must be on the user's PATH. Three different places supply that, and
picking the wrong one gives a bind that silently does nothing:

| command | supplied by |
| --- | --- |
| `ghostty`, `fuzzel`, `grim`, `slurp`, `swappy`, `hyprpicker`, `libnotify` | `home.packages` — `home/hyprland.nix` |
| `zen-beta` | `programs.zen-browser` — `home/browser.nix` |
| `caelestia` | `programs.caelestia.cli.enable` — `home/caelestia.nix`; without it every screenshot/clipboard/emoji bind fails with "command not found" |

`pkill`, `systemctl` and `wpctl` are system-side or already on PATH.

**Ignore the `kb*` table** in `variables.lua`. It holds 67 of the dots' own
bindings and *none* of them are read here — the binds actually in force are the
literal ones in the entry. It looks authoritative and is not; changing a `kb*`
key changes nothing.

## Checking a change

```sh
nix build .#checks.x86_64-linux.hypr-lua   # parses the tree, loads it, drives the gestures
nix run .#home-manager -- switch --flake .#user@<host>   # on the host; the human runs this
```

`nix fmt` does not touch `.lua`. What the check cannot catch is a **dispatcher
that does not exist** — the stub `hl` accepts anything, and a wrong API name in
real Hyprland silently does nothing. Probe it live instead:
`hyprctl eval 'assert(hl.dsp.window.<name>)'`. That is the other half of the
pair; see `sunflake-conventions` for the full technique.