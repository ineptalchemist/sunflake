# Ricing knobs: windows and the terminal

The exact key, current value, owning file and preview route for every appearance
knob this tree has tuned on the compositor's windows and the terminal inside
them. The shell's own surfaces (band, bar, panels) are mapped in
[SKILL.md](../SKILL.md) and [bar-and-drawers.md](bar-and-drawers.md); this page is
the other half.

**Provenance.** Values read from the tree and confirmed live on `portable` on
2026-10-20 with `hyprctl getoption`. Ghostty's option list is from
`ghostty +show-config --default` (1.3.1, 613 keys); it has no radius or corner
key despite what the compositor makes the window look like.

## Where a value goes, in order

1. **`home/hypr-vars.lua`** — the dots' variables, shallow-merged over
   `home/hypr/variables.lua`. Any key named there replaces the whole default.
   This is the first choice for anything listed in `variables.lua`.
2. **`home/hypr-user.lua`** — a raw `hl.config({...})` block, loaded last, for
   keys no variable exposes (opacity, `emulate_discrete_scroll`).
3. **A `-- sunflake delta:` edit in a ported file** — last resort. The files
   under `home/hypr/hyprland/` are the dots' and are kept near-verbatim so an
   upstream re-sync is mostly copying.
4. **`programs.ghostty.settings` in `home/hyprland.nix`** — everything inside
   the terminal.
5. **`programs.caelestia.settings` in `home/caelestia.nix`** — the shell's own
   drawings.

`home/hypr/variables.lua` is the dots' file: read it for key names, never edit
it. Its defaults are what `hypr-vars.lua` overrides.

## Hyprland: the window itself

| what you see | key in force | now | set by | file |
| --- | --- | --- | --- | --- |
| space between tiled windows | `general:gaps_in` | 5 | `windowGapsIn` | `home/hypr/variables.lua` |
| margin from windows to the screen edge | `general:gaps_out` | 10 | `windowGapsOut` | `home/hypr/variables.lua` |
| margin on a single-window workspace; also caps the shell band's visible width | `general:gaps_workspaces` | 20 | `workspaceGaps` | `home/hypr/variables.lua` |
| outline width | `general:border_size` | 1 | `windowBorderSize` | `home/hypr/variables.lua` |
| outline colour, focused / unfocused | `general:col.active_border` / `inactive_border` | scheme `primary` / `onSurfaceVariant` | `activeWindowBorderColour` / `inactiveWindowBorderColour` | `home/hypr/variables.lua` |
| corner radius | `decoration:rounding` | 10 (dots' default 15) | `windowRounding` | `home/hypr-vars.lua` |
| corner curve shape | `decoration:rounding_power` | 2 | `windowRoundingPower` | `home/hypr/variables.lua` |
| focused window opacity | `decoration:active_opacity` | 0.90 | literal | `home/hypr-user.lua` |
| unfocused window opacity | `decoration:inactive_opacity` | 0.85 | literal | `home/hypr-user.lua` |
| blur on/off | `decoration:blur.enabled` | `true` | `blurEnabled` | `home/hypr/variables.lua` |
| blur strength and cost | `decoration:blur.size` / `passes` | 8 / 2 | `blurSize` / `blurPasses` | `home/hypr/variables.lua` |
| blur behind transparent windows | `decoration:blur.xray`, `ignore_opacity` | `false`, `true` | `blurXray`; the rest literal | `variables.lua`, `decoration.lua` |
| shadow on/off | `decoration:shadow.enabled` | `true` | `shadowEnabled` | `home/hypr/variables.lua` |
| shadow reach and falloff | `decoration:shadow.range` / `render_power` | 15 / 4 | `shadowRange` / `shadowRenderPower` | `home/hypr/variables.lua` |
| shadow colour | `decoration:shadow.color` | scheme `inversePrimary` at `10` alpha | `shadowColour` | `home/hypr/variables.lua` |

`windowOpacity = 0.95` in `variables.lua` is **dead**: the dots' `rules.lua` read
it, that file was not ported, and the real opacities live in `hypr-user.lua`.
Changing it does nothing. `singleWindowGapsOut = 20` is dead for the same
reason — no ported file reads it.

The mapping from variable to key lives in `home/hypr/hyprland/general.lua` and
`decoration.lua`; those are the files to read when a variable's name and its
`hl.config` key differ.

## Ghostty: the margin inside the window

All in `programs.ghostty.settings` (`home/hyprland.nix`).

| key | now | what it does |
| --- | --- | --- |
| `window-padding-x` | 0 | left/right margin between the ring and the cell grid |
| `window-padding-y` | 0 | top/bottom margin |
| `window-padding-balance` | `true` | splits the sub-cell remainder evenly across all four edges |
| `window-padding-color` | `extend` | paints the padding with the nearest cell's colour |

- **Units are points, scaled by the monitor.** At 1.6, `5` → 8 device px and
  `4` → 6.4; `0` is exact and valid (`+validate-config` accepts it).
- **Each key takes one value or a pair.** `window-padding-x = left,right` and
  `window-padding-y = top,bottom`; a single value sets both sides.
- **Zero padding is not zero margin on every side.** The viewport is rarely an
  exact multiple of the cell size; with `window-padding-balance = true` that
  remainder is divided between all four edges — up to half a cell each. That is
  the residue that survives `window-padding-x/y = 0`.
- **`window-padding-balance = false`** makes the top-left cell hug the edge and
  dumps the whole remainder on the right and bottom. It is the only way to make
  the top-left truly flush, but it reintroduces the off-centre-ring problem the
  option was set to fix (the comment in `home/hyprland.nix` records the
  measurement).
- **The 4/5 values are the fallback**, not dead history: the comment above the
  block carries the pixel arithmetic and `window-padding-color` rationale for
  returning to them.
- **There is no content radius.** Ghostty 1.3.1 has no radius/corner key. The
  curve you see is Hyprland's `decoration:rounding` clipping the window surface;
  at padding 0 that clip reaches the terminal's painted background, so the
  content's corners are the window's corners. A rounded rect *inset* inside the
  window would need a `custom-shader` (GLSL) alpha mask — not a setting, and the
  corners go transparent rather than showing a card.

## The shell's edge (for contrast)

- `border.rounding` = 10 — screen-edge band curve, kept equal to windowRounding.
- `border.thickness` — unset (upstream 10, floor 2); it reserves an exclusive
  zone, so it moves windows; capped visually by `gaps_workspaces`.
- `border.smoothing` — unset (upstream 20), the blob blend where band meets bar.
- `appearance.rounding.scale` = 0.46875 — multiplier over the shell's token
  ladder, unrelated to either of the above.
- `appearance.transparency.enabled` = `true`; `base` and `layers` stay at
  upstream's 0.85 / 0.4 and are tuned through the shell's own controls.

See [SKILL.md](../SKILL.md) for the traps (unknown keys are ignored; lists
replace) and [bar-and-drawers.md](bar-and-drawers.md) for the surfaces.

## The 1.6 scale

Logical lengths land on whole device pixels only at multiples of 0.625
(1 / 1.6). The values chosen around this panel: rounding 10 → 16 device px;
ghostty `window-padding-y = 5` → 8; `x = 4` → 6.4 (the deliberate exception,
smallest step down); `border_size = 1` → snapped to 2 device px by Hyprland.
Re-do the arithmetic on a monitor with another scale.

## Applying and previewing

**Hyprland — live, then reverted by any reload:**

```sh
hyprctl eval 'hl.config({ general = { gaps_in = 0 } })'
hyprctl getoption general:gaps_in      # css gap data: 0 0 0 0
```

`hyprctl keyword` does **not** work on this config: the Lua parser is not the
legacy one, and answers `keyword can't work with non-legacy parsers. Use eval.`
An `eval` change lasts until the next `hyprctl reload config-only` — which every
home-manager switch runs — so a keeper has to be written to a file above.

**Ghostty — a process holds its config in memory:**

```sh
ghostty +show-config | grep window-padding   # what is deployed on disk
pkill -USR2 -x ghostty                       # re-read config (systemd ReloadSignal)
ghostty --window-padding-x=0 --window-padding-y=0   # one-window preview, no switch
ghostty +validate-config --config-file=/tmp/x.conf  # test a config file
```

**A new window is not a new process.** Windows and tabs opened by a running
ghostty inherit its in-memory config, so a rebuild does not reach them; the
session this was learned in had two windows on one pid, both started before the
switch. Reload with `SIGUSR2`, open a new window, and restart the process only
if padding still looks stale. Ghostty's own docs are explicit: *"Changing this
configuration at runtime will only affect new terminals, i.e. new windows,
tabs, etc."* — so judge it in a fresh window, not an existing one.

**The shell** watches `shell.json` and reloads live (50 ms debounce); the shell's
package is the only thing that needs a restart. `home/caelestia.nix` clears the
service's restart trigger on purpose.

## Probes

```sh
hyprctl getoption general:gaps_in          # 5
hyprctl getoption general:gaps_out         # 10
hyprctl getoption general:gaps_workspaces  # 20
hyprctl getoption general:border_size      # 1
hyprctl getoption decoration:rounding      # 10
hyprctl getoption decoration:rounding_power # 2.0
hyprctl getoption decoration:active_opacity   # 0.90
hyprctl getoption decoration:inactive_opacity # 0.85
hyprctl clients -j | jq -r '.[] | "\(.pid) \(.class) \(.title)"'  # which app owns a window
```
