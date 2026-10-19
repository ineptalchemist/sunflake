# The bar and the edge drawers

Everything the shell puts on a screen edge: the auto-hiding bar, and the drawers
that slide out of the other three edges. Read this when a change touches what the
shell draws at an edge; read [SKILL.md](../SKILL.md) when the question is *which
program* draws it — Hyprland or the shell — or for the traps that apply to any
`shell.json` change (lists replace; an unknown key is ignored).

**Provenance.** Every key and default below was read from the shell's source at the
revision pinned in `flake.lock` (`caelestia-dots/shell`, `a3a8fe59`) — the
`CONFIG_PROPERTY` values in `plugin/src/Caelestia/Config/*.hpp`, which is what the
build actually uses. **None of it has been probed on a running machine.** The
headers and upstream's README example config disagree in places (the README still
shows `bar.workspaces.activeTrail` as `false`, the header says `true`, and it omits
`bar.clock.showSeconds`); the header wins.

## Table of contents

- What sits on which edge
- The five surfaces
- `shell.json`, panel by panel
- Sizes: `shell-tokens.json`
- Per-monitor files
- When no key exists: the package
- Driving it at runtime
- Re-deriving this after a shell bump

## What sits on which edge

| panel | edge | what it is |
| --- | --- | --- |
| bar | **left**, vertical strip | `ColumnLayout` of entries in `modules/bar/Bar.qml`; the edge is *not* configurable |
| dashboard | top, full width | the clock/media/performance overlay |
| launcher | bottom, centred | app/wallpaper/action search |
| notifications | top-right | notification cards |
| sidebar | right, between notifications and utilities | the quick-toggle column |
| utilities | bottom-right | quick toggles, keep-awake, recorder, toasts |
| session | right, vertically centred | logout/reboot/shutdown |
| osd | right, vertically centred | volume/brightness sliders, offset when the sidebar or session is open |
| toasts | above utilities, right | transient status toasts |

The whole layout is built on the bar's width: `Panels.qml` and `Regions.qml` anchor
every drawer to `bar.implicitWidth` and inset by `border.thickness`. So the bar and
the band are the coordinates the rest is expressed in, and one of them is a token
(see below) rather than a setting.

Two behaviours of the bar worth knowing before tuning it (`BarWrapper.qml`):

- `contentWidth = sizes.bar.innerWidth + 2 * max(padding.small, border.thickness)`.
- Its reserved (exclusive) zone is that `contentWidth` **while the bar is shown** —
  `persistent`, or hovered/opened — and collapses to `border.thickness` while it is
  hidden. With `bar.persistent = false`, as here, windows slide under the hidden bar
  and are pushed out only while it is revealed.

## The five surfaces

| surface | where | wired in this tree? | reaches |
| --- | --- | --- | --- |
| `programs.caelestia.settings` → `shell.json` | `home/caelestia.nix` | yes, `force`d | every panel's behaviour and the bar's composition |
| `shell-tokens.json` | `~/.config/caelestia/` | **no** | the sizes and the token ladder behind every scale |
| `monitors/<name>/shell.json` and `…/shell-tokens.json` | `~/.config/caelestia/monitors/` | **no** | per-output overrides |
| `programs.caelestia.package` | `flake.nix`'s `caelestia` input | yes (upstream's default) | the QML itself: the bar's edge, the entry ids |
| shortcuts and IPC | `home/hypr/hyprland.lua` | yes | opening/closing panels at runtime |

Upstream's Home Manager module exposes **only** `settings` and `extraConfig` — both
write `shell.json`. Only that first row is wired in this tree; the token and
per-monitor files are ones this tree would have to own itself.

## `shell.json`, panel by panel

Only overrides belong in `settings`; the values this tree sets are commented in
`home/caelestia.nix`. Defaults below are upstream's, given where they are a trap or
an odd number.

**`bar`** — `persistent` (true), `showOnHover` (true), `dragThreshold` (20),
`excludedScreens` (regex list; the cheap way to drop the bar on one output),
`scrollActions.{workspaces,volume,brightness}`, `popouts.{activeWindow,tray,statusIcons}`.

- `bar.entries` — **the bar's composition and order**: `logo`, `workspaces`,
  `spacer`, `activeWindow`, `tray`, `clock`, `statusIcons`, `power`. These are the
  only ids `Bar.qml`'s `DelegateChooser` renders; an id outside the set draws
  nothing. The list replaces, so it must name everything wanted.
- `bar.statusIcons` — same mechanism for the icon cluster: `lockStatus`, `audio`,
  `microphone`, `kbLayout`, `network`, `bluetooth`, `battery` (upstream enables
  lockStatus/network/bluetooth/battery).
- `bar.workspaces` — `shown` (5), `displayType` (`shapes`|`text`|`icons`),
  `specialDisplayType`, `capitalisation` (`preserve`|`upper`|`lower`), `label` /
  `occupiedLabel` / `activeLabel`, `showWindows`, `maxWindowIcons`, `activeTrail`
  (true in the header), `perMonitor`, `workspaceIcons` / `specialWorkspaceIcons`
  (icon rules), `windowIcons` (regex → icon), `ignoredTags` (default `hide_in_bar`,
  `xwl_popup`).
- `bar.activeWindow` — `compact`, `inverted`, `showOnHover`.
- `bar.tray` — `background`, `recolour`, `compact`, `hiddenIcons`, `iconSubs`.
- `bar.clock` — `background`, `showDate`, `showIcon` (true), `showSeconds` (false).

**`dashboard`** — `enabled`, `showOnHover` (true), `showDashboard`, `showMedia`,
`showPerformance`, `showWeather`, `showClockSeconds`, `dragThreshold` (50),
`performance.{showBattery,showGpu,showCpu,showMemory,showStorage,showNetwork}`.

**`launcher`** — `enabled`, `showOnHover` (false), `maxShown` (7), `maxWallpapers`
(9), `dragThreshold` (50), `favouriteApps`, `hiddenApps`, `actions` (the
`>action` list, with `enableDangerousActions` guarding the dangerous ones),
`specialPrefix` (`@`), `actionPrefix` (`>`), `vimKeybinds`, `useFuzzy.*`.

**`sidebar`** — `enabled`, `showOnHover` (false, so it opens by keybind or drag
rather than on hover), `minHoverThreshold` (200), `dragThreshold` (80).

**`utilities`** — `enabled`, `maxToasts` (4), `cards.{keepAwake,recorder,quickToggles}`,
`quickToggles` (list: `wifi`, `bluetooth`, `mic`, `settings`, `gameMode`, `dnd`,
`vpn`), `toasts.*` (one bool per restart/state toast), `vpn.{enabled,provider,selectedProvider}`.

**`osd`** — `enabled`, `hideDelay` (2000), `enableBrightness`, `enableMicrophone`.

**`notifs`** — `expire`, `fullscreen` (`On`|`Off`), `defaultExpireTimeout` (5000),
`fullscreenExpireTimeout` (2000), `clearThreshold` (0.3), `expandThreshold` (20),
`actionOnClick`, `groupPreviewNum` (3), `openExpanded`.

**`session`** — `enabled`, `dragThreshold` (30), `vimKeybinds`, `icons.{logout,shutdown,hibernate,reboot}`,
`commands.{…}` (a command per action).

Cross-cutting: `general.showOverFullscreen` (whether the drawers may draw above
fullscreen), `appearance.rounding|spacing|padding|font.scale`, `appearance.deformScale`,
`appearance.transparency.{enabled,base,layers}`, `appearance.anim.durations.scale`,
`border.{thickness,rounding,smoothing}`.

## Sizes: `shell-tokens.json`

`~/.config/caelestia/shell-tokens.json` is where the dimensions live. The bar has no
size key in `shell.json` at all — its width is `sizes.bar.innerWidth` (40).

| token | sizes |
| --- | --- |
| `sizes.bar.innerWidth` | **the bar's width** (40); the rest of `sizes.bar` is the width of its pop-outs (`windowPreviewSize` 400, `trayMenuWidth` 300, `batteryWidth` 250, `networkWidth`/`audioWidth`/`kbLayoutWidth` 320) |
| `sizes.sidebar.width` / `sizes.utilities.width` | the right-edge drawers (430 each); `sizes.utilities.toastWidth` (430) |
| `sizes.launcher.{itemWidth,itemHeight,wallpaperWidth,wallpaperHeight}` | the bottom drawer (600 × 57, 280 × 200) |
| `sizes.osd.{sliderWidth,sliderHeight}` | the OSD (30 × 150) |
| `sizes.session.button` | session buttons (80) |
| `sizes.notifs.{width,image,badge}` | notification cards (430) |
| `sizes.dashboard.*` | the dashboard's sub-elements (tabs, media, performance cards, weather) |
| `sizes.nexus.*`, `sizes.lock.*`, `sizes.winfo.*` | nexus, lock screen, window info |
| `appearance.{rounding,spacing,padding,fontSize,animDurations,curves}.*` | the base ladder every `shell.json` scale multiplies |

To use it here, own the file with `xdg.configFile."caelestia/shell-tokens.json".text
= builtins.toJSON { … }` in `home/caelestia.nix` — upstream's module has no option
for it. Whether it needs `force` like `shell.json` is **not established**: the shell
saves through `Settings/RootNode::saveToFile`, and the token root is constructed the
same way as the shell one, so a GUI write is not ruled out. Adopt it, then check on
the host that the next switch does not report a clobber. Upstream calls this
"advanced" and warns the keys may change between versions — treat it as more fragile
than `shell.json`, and re-derive it from `tokens.hpp` at the pinned revision.

## Per-monitor files

`~/.config/caelestia/monitors/<name>/shell.json` (and `…/shell-tokens.json`)
override the global config for the monitor named by `hyprctl monitors -j`. Not wired
here — it would be another `xdg.configFile` entry. Two things to know before
reaching for it:

- **Only some options respect it.** Upstream's README lists the ignored ones;
  roughly: `appearance.anim.*` and `transparency.*`, `bar.tray.{hiddenIcons,iconSubs}`,
  `bar.workspaces.{ignoredTags,specialWorkspaceIcons,windowIcons,workspaceIcons}`,
  most of `general.*`, `launcher`'s app/action lists, `services.*`, `paths.*` and
  `utilities.{toasts,vpn}`.
- For the common case — *do not draw the bar on this output* — `bar.excludedScreens`
  in the global config is one regex and needs no extra file.

## When no key exists: the package

Two things are hardcoded and cannot be moved by configuration:

- **The bar's edge** — `ContentWindow.qml` gives the `BarWrapper` top/bottom anchors
  and no horizontal one, and every drawer is positioned from `bar.implicitWidth`.
- **The bar's entry ids** — `Bar.qml`'s `DelegateChooser` has one branch per id
  (`logo`, `workspaces`, `spacer`, `activeWindow`, `tray`, `clock`, `statusIcons`,
  `power`). There is no generic "run this widget" entry.

A new widget, or the bar on another edge, is therefore a patch to the shell's QML via
`programs.caelestia.package` — which gives up the "bump the flake input" re-sync.
Prefer a config key; if upstream has none, that is a feature request, not a local
patch.

## Driving it at runtime

The shell registers global shortcuts (Hyprland `hl.dsp.global`), all already usable
here: `caelestia:{launcher,launcherInterrupt,dashboard,session,sidebar,utilities,showall,nexus}`.
`showall` toggles launcher + dashboard + OSD + utilities together. `home/hypr/hyprland.lua`
binds several of them; a new bind goes there, not in `variables.lua`'s ignored `kb*` table.

It also exposes an IPC target `drawers` (`toggle`/`list`/`isOpen`) and a
`nexus` one. **`caelestia shell …` does not work in this tree** — the CLI's shell
subcommands go through `qs`, which is not on the user's PATH (see
`sunflake-conventions`); restart the shell through its systemd unit instead.

## Re-deriving this after a shell bump

The key lists above come from source, so a bump can stale them. Re-read the same
places, in this order:

- **The schema** — `plugin/src/Caelestia/Config/{bar,border,appearance,dashboard,launcher,sidebar,utilities,osd,notifs,session,general}config.hpp`
  and `tokens.hpp` at the revision in `flake.lock`. `CONFIG_PROPERTY` is per-monitor
  overridable; `CONFIG_GLOBAL_PROPERTY` is not. `configattached.hpp` is how QML reads it.
- **The prose** — upstream's `README.md`: the *Example configuration* block lists
  everything (`bar`, `dashboard`, … `paths`) and the *Per-monitor configuration*
  section carries the ignored-options list. Treat it as lagging: check the headers.
- **The geometry** — `modules/drawers/{Drawers,ContentWindow,Panels,Regions,Exclusions}.qml`
  for what is anchored where, `modules/bar/{Bar,BarWrapper}.qml` for the entries and
  the bar's own width, `modules/Shortcuts.qml` for the shortcut and IPC names.
- **Live, on the host** — `grep -n '"bar"' ~/.config/caelestia/shell.json` for what
  was deployed, `hyprctl layers` for the shell's surfaces
  (`caelestia-border-exclusion`, `caelestia-drawers`), `hyprctl monitors` for the
  reserved zone.
