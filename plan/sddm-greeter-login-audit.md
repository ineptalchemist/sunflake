# SDDM greeter and session-stack audit

Status: **greeter fix shipped** (`9dd5d2d`). The `nixos-rebuild` exit-101 is an
upstream panic, not a config error. The portal app-ID problem is a deliberate
open follow-up. Audit written 2026-10-19.

> **Update 2026-11-19: theme replaced.** The Catppuccin-corners theme below was
> swapped for sddm-astronaut (customised) in `modules/features/sddm`. It is the
> same class of QML-import trap, one generation newer: astronaut imports
> `QtQuick.Effects` and `QtMultimedia` rather than `Qt5Compat.GraphicalEffects`,
> and takes `qt6.qtsvg`, `qt6.qtmultimedia` and `qt6.qtvirtualkeyboard` in
> `extraPackages` instead of `qt5compat`. The "greeter rendering" follow-up below
> now applies to astronaut.

## The greeter theme

The Catppuccin theme never rendered: three of its components import
`Qt5Compat.GraphicalEffects`, which was not on the greeter's QML import path.
SDDM silently fell back to its embedded theme:

```text
components/PowerPanel.qml:3:1: module "Qt5Compat.GraphicalEffects" is not installed
Main.qml:45:9: Type LoginPanel unavailable
Fallback to embedded theme
```

Fix, now in `modules/features/sddm/default.nix`:

```nix
extraPackages = [ pkgs.qt6.qt5compat ];
```

`extraPackages` is the only path from a package to the greeter's
`NIXPKGS_QT6_QML_IMPORT_PATH`; the theme's own `propagatedBuildInputs` are not
read. Verified with `qmllint` against the greeter's path: the broken wrapper
fails on exactly the three files, the fixed one is clean. Rendering itself
(font, corner radius) still needs a real login.

## The exit-101 panic

`nixos-rebuild switch` exited 101 on 2026-10-19. The build had succeeded and
generation 16 booted; nothing was half-applied. `switch-to-configuration-ng`
has no `exit(101)` path, and the expected `error!` line was absent, so it
panicked. Upstream `NixOS/nixpkgs#462179`: SIGPIPE is ignored, and the next
`eprintln!` after the terminal closes hits EPIPE and unwinds. Stopping greetd
had closed the pipe. The fix (`#506897`) is not in the 26.05 pin. Practical
rule: do not change the display manager from the session it runs in.

## The stack as it actually runs

```text
SDDM (VT1, weston kiosk compositor hosting the Qt6 greeter)
└─ sddm-helper ── PAM ── uwsm start -e -D Hyprland hyprland.desktop   [VT2]
     └─ wayland-session@hyprland.desktop.target
          ├─ wayland-session-pre@…            vars, autostart prep
          ├─ wayland-session-envelope@…       scopes the units
          ├─ wayland-session-xdg-autostart@… → xdg-desktop-autostart.target
          └─ wayland-session-bindpid@…
     graphical-session-pre.target → graphical-session.target
          ├─ caelestia.service, cliphist{,-images}.service, hyprpolkitagent.service
```

The spine matches the canonical UWSM setup: `systemd.enable = false` in the
Home Manager Hyprland module, session apps carry `WantedBy`, `PartOf` and
`After=graphical-session.target`, and `Type=wayland`/`Class=user` are correct.

Two details worth keeping:

- In 26.05, `programs.hyprland.withUWSM` does **not** generate
  `hyprland-uwsm.desktop`. Both session files come from the Hyprland package;
  `programs.uwsm.waylandCompositors` stays empty. Do not populate it: two
  packages would occupy the same relative path in the profile, and one wins
  silently.
- SDDM preselects `sessionModel.lastIndex`; with no `state.conf` that is row 0.
  Row 0 is the UWSM entry only because `-` sorts before `.`. One login via the
  bare entry would make the shell-less session the permanent default. The
  README's "pick the uwsm-managed one" is actionable; the greeter does default
  to it today, by accident.

## The invisible greeter cursor (2026-12-02)

Status: fixed and verified 2026-12-02. The earlier theme work was necessary but
not causal. The full trace, mechanism and re-apply notes are in
[`sddm-greeter-cursor.md`](sddm-greeter-cursor.md).

The real greeter under `WAYLAND_DEBUG=1` (temporary
`/etc/sddm.conf.d/99-debug.conf`, removed after the capture) showed the seat
advertise `capabilities(6)` — keyboard and touch — when the greeter mapped, then
`capabilities(7)` about five seconds later. By then the greeter's fullscreen
surface already had pointer focus, but the client had no `wl_pointer` when
focus was set, so weston's `pointer->focus_serial` stayed 0. When Qt bound
`wl_pointer#32`, weston synthesised:

```text
wl_pointer#32.enter(0, wl_surface#22, 96.875, 108.590)
```

QtWayland stores that in `mEnterSerial`, and
`QWaylandInputDevice::Pointer::updateCursor()` returns early while it is 0.
The greeter therefore never called `wl_pointer.set_cursor`; motion alone does
not create a cursor surface. A monitor hotplug re-enters with a real serial,
which is why the upstream symptom (sddm#2214) is "cursor appears after
replugging a monitor".

`patches/weston-pointer-enter-serial.patch`, applied through an overlay in
`modules/features/sddm`, gives that synthetic enter a real serial and stores it
in `focus_serial` so the client's later `set_cursor` passes weston's check. The
theme and `XCURSOR_PATH` config stays; it is what lets Qt send the right cursor
once it has a serial. `modules/checks/sddm-cursor` fails if the patch is lost.

## Open follow-ups

1. **Portal app IDs.** `hyprpolkitagent` logs `App info not found for ''` on
   every login (`hyprpolkitagent` ships no desktop file at all; that one is an
   upstream packaging gap). The `org.quickshell` warning was resolved in
   `home/caelestia.nix` by shipping the 5-line `NoDisplay=true`
   `org.quickshell.desktop` entry via `xdg.dataFile`. Polkit itself works — the
   agent registers directly.
2. **Bare session entry.** `modules/features/hyprland` now sets
   `services.displayManager.defaultSession = lib.mkDefault "hyprland-uwsm"` so
   SDDM explicitly defaults to the UWSM session. No nixpkgs option hides the
   bare `hyprland.desktop` entry itself; hiding it would mean editing a file out
   of the system path at activation.
3. **Greeter rendering.** Imports resolve, but the font and corner radius still
   fall back. Only a real greeter run proves the look.

Benign logs recorded so they are not chased again: `gkr-pam` "daemon control
file" (gnome-keyring still unlocks), `/home/user/.face` warnings (cosmetic),
and `xdg-desktop-portal` "Could not get pidns" (inherent to a sandbox).
