---
name: sunflake-hyprland
description: A map of the desktop layer — Hyprland's Lua config and the Caelestia shell's settings, bar and edge panels: which file or key owns which visual, ours versus the dots'. Read before editing home/hypr/ or home/caelestia.nix.
---

# The desktop layer

Two programs draw what is on screen, and they read two different config
surfaces. **Hyprland** draws the windows — outlines, corners, gaps, shadows,
blur. The **Caelestia shell** draws everything over them: the bar, drawers,
panels, notifications, OSD, lock screen, and the screen-edge band. Its settings
are JSON generated from Nix, not Lua. Which surface owns a setting is the first
question to answer.

Hyprland's config here is **Lua in its own directory tree**, `home/hypr/`, deployed
to `~/.config/hypr/`. It is *not* a `settings`/`extraConfig` block in Nix —
`home/hyprland.nix` explains the wiring and deliberately sets neither option,
so nothing fights over the file.

This is a **map**. The rules — who owns `~/.config/hypr/`, the order a change
belongs in, the `hypr-lua` check, the traps that do not error — are in
`sunflake-conventions`. Read those there, not here.

## The Lua tree: ours vs. theirs

Every file in `home/hypr/` is one of two things:

- **Ours** — `hyprland.lua` (the entry) is sunflake's.
- **The dots'** — ported verbatim from `github.com/caelestia-dots/caelestia`
  (GPL-3.0-only), synced at `639dd6e`. Every deviation is marked with a
  `-- sunflake delta:` comment. Two ported files carry deltas today:
  `hyprland/gestures.lua` (the park/recall gestures replace upstream's
  special-workspace toggle and suspend, and upstream's `utils.functions`
  require goes with them) and `utils/functions.lua` (the `btop` command
  launches `ghostty`, not upstream's `foot`).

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

`utils/functions.lua` is a helper library (`wsaction` and friends), ported for
re-sync parity: nothing in this tree calls it — upstream's callers
(`keybinds.lua`, `rules.lua`, `execs.lua`) were not ported, and the gestures
delta dropped its last use. `utils/json.lua` is vendored rxi json.lua. Neither
is a place to make settings changes.

## Where a Hyprland change belongs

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

## The shell: `home/caelestia.nix`

The shell's own configuration — the bar, drawers, dashboard, launcher,
notifications, OSD, lock, sidebar, and the screen-edge band — is one Nix
attribute set:

```nix
programs.caelestia.settings.<path> = <value>;
```

Upstream's home-manager module turns it into JSON at
`~/.config/caelestia/shell.json`. This tree forces the file: the shell's own
GUI would otherwise be a second writer, and a GUI save fails by design. The
shell watches it and reloads live — a 50 ms debounce, retries for a
half-written file, and explicit handling for the file being replaced. Home
Manager deliberately does **not** restart the shell (`X-Restart-Triggers` is
cleared in `home/caelestia.nix`); see *Applying a change* below.

Only overrides belong in `settings`. Upstream's defaults are in the shell
source, and the reason for each value this tree sets is in the comment above
the key in `home/caelestia.nix`. That file is the source of truth for the
values; this section is the map of which surface owns them.

### Who draws what

| what is on screen | drawn by | controlled by | live probe |
| --- | --- | --- | --- |
| window outline, focus ring | Hyprland | `general:border_size` ← `windowBorderSize` (`home/hypr/variables.lua`, the dots' 1) | `hyprctl getoption general:border_size` |
| window corners | Hyprland | `decoration:rounding` ← `windowRounding` (the dots' 15; 10 in `home/hypr-vars.lua`) | `hyprctl getoption decoration:rounding` |
| screen-edge band width, and the space it reserves | the shell | `border.thickness` in `settings` (unset → upstream's 10; floor 2) | `hyprctl monitors` (`reserved:`), `hyprctl layers` (`caelestia-border-exclusion`) |
| screen-edge band corner and blend | the shell | `border.rounding` (10), `border.smoothing` (unset → upstream's 20) | visual; the layer is `caelestia-drawers` |
| panels, cards, buttons corners | the shell | `appearance.rounding.scale` (0.46875; a multiplier over the shell's token ladder, not a pixel value) | visual; not `decoration:rounding` |
| the margin *inside* a window, between the ring and the terminal grid | ghostty | `window-padding-x` / `-y` (0), `window-padding-balance` (true), `window-padding-color` (`extend`) — `programs.ghostty.settings` in `home/hyprland.nix` | `ghostty +show-config`; a fresh window, since padding only applies to new terminals |
| bar hide and reveal | the shell | `bar.persistent` (false; `showOnHover` defaults true) | visual |
| bar width, and the space it reserves | the shell | `sizes.bar.innerWidth` in `shell-tokens.json` (40, plus `max(padding.small, border.thickness)` each side) — **not** a `bar.*` key | `hyprctl layers`, `hyprctl monitors` (`reserved:`) |
| terminal the shell launches | the shell | `general.apps.terminal` (`[ "ghostty" "-e" ]`; the `-e` is load-bearing) | not a Hyprland keybind |
| status icons | the shell | `bar.statusIcons` (the whole list; see below) | visual |

The first two rows are Hyprland's. The third is the one that looks like "the
border" and is not a window border. `windowBorderSize` is a dots variable; if
it ever needs a new value, add it to `home/hypr-vars.lua` — never edit
`variables.lua`.

Every window and terminal knob in that table — its exact key, current value,
units and preview route — is listed in
[references/ricing-knobs.md](references/ricing-knobs.md).

### The bar and the edge drawers

The bar is a vertical strip on the **left** edge, and the "toolbars near the
edges" are separate drawers: dashboard (top), launcher (bottom), notifications
(top-right), sidebar / utilities / session / OSD (right). The shell's settings
cover all of them — which keys own which panel, the sizes that live *outside*
`shell.json` (`shell-tokens.json`, where the bar's own width is), the unwired
per-monitor files, and the two things hardcoded in the QML (the bar's edge, and
its entry ids) — are in [references/bar-and-drawers.md](references/bar-and-drawers.md).

### Traps

- **`border.*` is not the window border.** `border.thickness` is the shell's
  screen-edge band, and it is also an exclusive zone on every edge: raising it
  reserves screen space and moves windows. Hyprland's per-window outline is
  `general:border_size`, fed by `windowBorderSize`. A past attempt set the
  shell's band to 4 and then 18 expecting a bolder window outline; it only
  changed the band's width and moved the windows.
- **A key the shell does not know does nothing.** `settings` is
  `attrsOf anything`, so a typo or an invented key evaluates and switches
  cleanly; the shell logs `Unknown option <path>`, quarantines it, and carries
  on. `border.color` is the cautionary example: it existed only under a local
  patch, reverted in `a4fd726`. Check the key against the locked shell's schema
  before adding it.
- **Lists replace; they do not merge.** Elements parsed from `shell.json` have
  no fallback, so `bar.statusIcons` must name every icon wanted, in order. Omit
  one and it disappears from the bar; an id outside the bar's set renders
  nothing. `general.apps.terminal` is a list for the same reason.
- **The three roundings are independent.** `decoration:rounding` rounds
  windows, `border.rounding` rounds the screen-edge band, and
  `appearance.rounding.scale` multiplies the shell's internal token radii. The
  first two are kept equal here (10); the third is 0.46875.
- **A value that cannot land on a device pixel is a value to distrust.** This
  panel runs at scale 1.6 (2560×1600 for a 1600×1000 logical desktop), so a
  logical length is only exact when it is a multiple of 0.625. The roundings
  (10, 0.46875 × 4 = 3 device px and up) are chosen for that; a corner radius
  that lands mid-pixel is anti-aliased rather than drawn. The ghostty paddings
  now at 0 are exact by definition; the 4/5 fallback carried the same
  arithmetic — 5 points → 8 device px, and 4 → 6.4 as the deliberate smallest
  step down, accepted for a slightly tighter side margin (it can also let the
  grid take one more column, which moves the visible margin by more than the
  1.6 px the padding loses). `windowBorderSize = 1` is the other exception that
  needs no change — Hyprland snaps it to 2 device px, which is what the ring
  measures on screen. Re-do the arithmetic for a monitor with another scale;
  the comments in `home/hypr-vars.lua` and `home/hyprland.nix` carry it.
- **The ring is centred on the window *box*, not on what the client paints.**
  Hyprland's 1px outline traces the box it laid out; anything the client leaves
  unpainted inside that box reads as the ring being off-centre. Ghostty was the
  offender: its `window-padding-balance` defaults to false, which anchors the
  cell grid's top-left corner to the window edge and collects the leftover from
  the grid not dividing the window exactly on the right and bottom (measured: a
  4-device-px margin at the top against 10 on the right and 16 at the bottom).
  The fix is set in `home/hyprland.nix`; a window whose content is off-centre
  should be checked there before `border_size` is blamed. The padding's
  *colour* is a separate trap: `window-padding-color` defaults to `background`,
  so the ring is painted with the terminal's background rather than the app's.
  A full-screen TUI that paints its own background (OpenCode/Palenight, btop,
  zellij) then shows a grey frame; `extend` is the fix, with `extend-always`
  as the fallback for Ghostty's vertical heuristics.
- **`border.thickness` is clamped.** Upstream's 10 is the default, the floor is
  2 (`BorderConfig::minThickness`), and fullscreen animates the band to zero.
  The band is painted inward from the screen edge, so a width past the
  workspace gap reads as a frame under the windows rather than a bolder band.
- **Zero ghostty padding is not zero margin.** `window-padding-balance = true`
  splits the sub-cell remainder across all four edges (up to half a cell), so
  `window-padding-x/y = 0` still shows a small even margin; `false` hugs the
  top-left but reintroduces the off-centre ring above. Padding is read by the
  ghostty *process*, not per window — a rebuild does not reach windows opened
  by an already-running instance. Reload with `pkill -USR2 -x ghostty`, then
  open a new window. Exact keys and current values:
  [references/ricing-knobs.md](references/ricing-knobs.md).

### Finding a setting

Upstream's README has a **Configuring** section and an **Example
configuration** that lists every option with its default. The headers in the
shell source are the schema the running build actually uses — defaults, types
and clamps (`plugin/src/Caelestia/Config/borderconfig.hpp`,
`appearanceconfig.hpp`, `barconfig.hpp`, `generalconfig.hpp`, ...). Use the
revision pinned in `flake.lock`'s `caelestia` input; the README is the readable
list, the headers settle an edge case.

### Applying a change

A `shell.json` change is live: the shell watches the file and reloads. Home
Manager clears the service's `X-Restart-Triggers` so a switch never restarts the
shell inside the activation window — a restart while the session was locked has
wedged the screen before, needing a forced power-off. Restart deliberately if
the **package** changed: `SUPER + CTRL + SHIFT + R`, or log out and back in.
Inside the sandbox there is no user systemd bus, so that is the human's action.

## Keybinds

All in `hyprland.lua`, near the bottom, `mod = "SUPER"`. The `caelestia:*` names
are the **shell's** global shortcuts — its key names are ours, the shortcut names
are upstream's.

A bind runs in the user's environment, not the shell's wrapped PATH, so whatever
it launches must be on the user's PATH. Three different places supply that, and
picking the wrong one gives a bind that silently does nothing:

| command | supplied by |
| --- | --- |
| `ghostty` | `programs.ghostty.enable` — `home/hyprland.nix` |
| `fuzzel`, `grim`, `slurp`, `swappy`, `hyprpicker`, `libnotify` | `home.packages` — `home/hyprland.nix` |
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

The compositor can also be probed live, from the sandbox too:

```sh
hyprctl getoption general:border_size    # 1
hyprctl getoption decoration:rounding    # 8
hyprctl monitors                         # reserved: 10 10 10 10
hyprctl layers                           # caelestia-border-exclusion, caelestia-drawers
```

`hyprctl layers` is the shell-side probe: the four `caelestia-border-exclusion`
surfaces are the exclusive zone `border.thickness` reserves, and
`caelestia-drawers` paints the band. The sandbox cannot read the host's
`~/.config/caelestia/shell.json` — its `$HOME` is not the host's home — so
check the deployed JSON after a switch on the host:
`grep border ~/.config/caelestia/shell.json`.

`nix fmt` does not touch `.lua`. What the check cannot catch is a **dispatcher
that does not exist** — the stub `hl` accepts anything, and a wrong API name in
real Hyprland silently does nothing. Probe it live instead:
`hyprctl eval 'assert(hl.dsp.window.<name>)'`. That is the other half of the
pair; see `sunflake-conventions` for the full technique.