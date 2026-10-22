# Plan: Sunflake app wheel — hold-to-open radial launcher

Status: **planned, not implemented.** Saved 2026-10-20.

## Goal

A hold-to-open "weapon wheel" that launches a curated set of programs without
patching Caelestia.

- **Interaction**: hold a key, flick the pointer into a sector, release to
  launch. Releasing in the centre deadzone cancels.
- **Key**: `ALT + Space`, with no `release = true` on the Hyprland bind.
- **Integration**: a standalone Quickshell config run as a user service, not a
  Caelestia QML patch.
- **Hosts**: `user@tower` and `user@portable`.
- **Theme**: read `~/.local/state/caelestia/scheme.json`, the same palette the
  shell reads.

## Why standalone

Caelestia 1.0.0 is a fixed Quickshell shell, not a widget host. `bar.entries`
only enables/reorders the fixed ids; the bar's `DelegateChooser` has no
fallback; panels and drawers are fixed layouts; the launcher is a vertical list,
not a radial menu; and Nexus' plugin page is a placeholder. A true radial widget
therefore needs either a separate Quickshell configuration or a patch to
`programs.caelestia.package`. This plan uses the former: it survives Caelestia
bumps and adds no second maintenance patch.

## Key technical fact

Hyprland's global-shortcut protocol sends both edges of a normal `global` bind.
Quickshell's `GlobalShortcut` exposes `onPressed` / `onReleased`, so the bind
must not use `release = true`: press opens the wheel, release commits.

`ALT + Space` is deliberate. The tree binds bare Super as a release launcher
(`SUPER + SUPER_L`), so releasing Super after a Super chord can re-fire the
Caelestia launcher. No current bind uses `ALT + Space`.

## Files

| file | purpose |
| --- | --- |
| `home/wheel.nix` | app list, generated `apps.json`, Quickshell package, config dir, systemd unit |
| `home/wheel/shell.qml` | `ShellRoot`, `GlobalShortcut`, cursor query, per-screen wheels |
| `home/wheel/Wheel.qml` | full-screen overlay, ring, selection, launch |
| `home/wheel/AppButton.qml` | one app button |
| `home/wheel/Theme.qml` | `Scope` + `FileView` reading `scheme.json`, with fallback palette |
| `home/hypr/hyprland.lua` | one `hl.bind` for the hold shortcut |
| `modules/home-manager.nix` | add `../home/wheel.nix` to both graphical hosts |

Use the Quickshell package from `inputs.caelestia.inputs.quickshell`, not
`pkgs.quickshell`, so the wheel runs the same 0.3.2 build as the shell.

## Behaviour

`shell.qml` keeps `opened`, `targetScreen`, `selected` and `armed`. On press it
runs `hyprctl cursorpos -j`, picks the screen containing the point, and shows
the overlay there. On position change it computes the angle from the centre,
normalises it, and selects `round(angle / step) % apps.length`; a centre
deadzone clears the selection. It arms only after the pointer moves ~8 px, so a
clamped centre cannot select a sector at t=0. On release it launches
`Quickshell.execDetached(apps[selected].command)`.

The overlay is a `PanelWindow` on the overlay layer with
`ExclusionMode.Ignore`, `keyboardFocus: None`, transparent background, a scrim,
a disc, a ring, and eight circular buttons. Selection uses
`primaryContainer` / `onPrimaryContainer` with a short scale animation.

## Default ring

1. Terminal — `ghostty`
2. Zen — `zen-beta`
3. Files — `thunar`
4. Monitor — `ghostty -e btop`
5. Files TUI — `ghostty -e yazi`
6. Mixer — `pavucontrol`
7. PDF — `zathura`
8. Images — `imv`

Six to eight apps is the comfortable maximum.

## Risks to check on the host

- `PanelWindow`, `WlrLayershell`, `GlobalShortcut`, `FileView`, `Process` and
  `Quickshell.execDetached` all exist in Quickshell 0.3.2, but confirm with
  `qmllint` and the journal.
- `keyboardFocus: None` must not prevent pointer hover; fall back to `OnDemand`
  if it does.
- `hyprctl cursorpos -j` must return valid JSON; fall back to the focused
  screen's centre.
- The service starts on `graphical-session.target`; add `After=hyprland.service`
  (or the UWSM equivalent) if the global shortcut warns that the protocol is
  missing.
- The wheel is a second Quickshell process; that is the cost of not patching the
  shell.

## Validation

`nix fmt`, `qmllint` with the Caelestia Quickshell import path, then build both
home configurations. On `portable`: `systemctl --user status sunflake-wheel`,
`hyprctl globalshortcuts | grep sunflake-wheel`, hold `Alt+Space`, flick,
release, and watch `journalctl --user -u sunflake-wheel -f`.
