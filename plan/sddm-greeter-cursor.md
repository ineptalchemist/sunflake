# The invisible SDDM greeter cursor

Status: **fixed and verified 2026-12-02**. The workaround is
`patches/weston-pointer-enter-serial.patch`, applied by
`modules/features/sddm`; `patches/README.md` has the re-apply recipe.

## Symptom

The SDDM greeter (sddm-astronaut on weston 15.0.1, Qt 6.11.2) rendered the
login screen but never drew a mouse cursor. The pointer still moved and
clicked — buttons and the password field responded — there was simply nothing
visible under it. The cursor worked normally in the Hyprland session and in a
nested weston running the same greeter with the same environment, so the
cursor theme itself was not the problem. Upstream reports that a monitor
hotplug makes the cursor appear; that is the symptom in
[sddm#2214](https://github.com/sddm/sddm/issues/2214).

## What was ruled out first

The `Theme`/`GreeterEnvironment` work was necessary, but none of the earlier
attempts was causal:

- `Theme.CursorTheme` / `CursorSize` and `General.GreeterEnvironment` with
  `XCURSOR_PATH` are correct. SDDM injects them, and the greeter loads the
  theme with no `Could not load cursor theme` warning.
- `[shell] cursor-theme` in `weston.ini` reaches only weston's *nested
  wayland* backend, not the DRM greeter. It was removed.
- Running the greeter under a nested weston with `WAYLAND_DEBUG=1` showed a
  valid 24×24 ARGB cursor and `wl_pointer.set_cursor`, so Qt's theme loading
  and the buffer path were fine.
- The hardware cursor plane was suspected next, but the upstream
  `cursors_are_broken` debug toggle (Super+Shift+Space, then C) did not make
  the cursor appear. That was the clue that there was no cursor surface at
  all, not a plane-presentation problem.

## The capture

A temporary `/etc/sddm.conf.d/99-debug.conf` (removed after the run) overrode
only two keys for the next SDDM start:

```ini
[General]
GreeterEnvironment=XCURSOR_PATH=/run/current-system/sw/share/icons,WAYLAND_DEBUG=1,QT_LOGGING_RULES=qt.qpa.wayland*=true

[Wayland]
CompositorCommand=<current weston> --shell=kiosk -c <current weston.ini> --debug --logger-scopes=drm-backend
```

One reboot, then the greeter ran with the real DRM backend and logged its
Wayland protocol. The relevant part of the trace:

```text
[133621.074] wl_seat#10.capabilities(6)          # keyboard + touch, no pointer
[133621.453] wl_seat#10.get_keyboard(...)
[133621.463] wl_seat#10.get_touch(...)

[138544.827] wl_seat#10.capabilities(7)          # pointer arrives ~5 s later
[138545.591] wl_seat#10.get_pointer(new id wl_pointer#32)
[138545.791] wl_pointer#32.enter(0, wl_surface#22, 96.875, 108.590)
[138552.550] wl_pointer#32.motion(18708, 92.434, 120.137)
...
```

There is an `enter`, then motion events, and **no `set_cursor` anywhere**.
Qt never gave weston a cursor surface, so weston had nothing to draw. This is
also why the earlier theme, `XCURSOR_PATH`, `weston.ini`, and plane-toggle
attempts all missed: the break is before the cursor buffer exists.

## Mechanism

The race is between the seat gaining pointer focus and the client binding
`wl_pointer`:

1. Weston maps the greeter's fullscreen surface while the seat advertises
   only keyboard and touch (`capabilities(6)`). The seat adds the pointer
   device a few seconds later; in the captured boot that coincided with the
   first pointer motion, but the exact cause of the delay was not investigated
   because the serial race is independent of it.
2. `weston_pointer_set_focus()` in `libweston/input.c` sends the real enter
   and assigns `pointer->focus_serial` only inside
   `if (pointer_client && refocus)`. The greeter has no `wl_pointer` resource
   yet, so `pointer_client` is `NULL`; `focus_serial` stays **0**.
3. When Qt binds `wl_pointer`, `seat_get_pointer()` synthesises an enter for
   the already-focused surface using `pointer->focus_serial` — the zero from
   step 2.
4. QtWayland's `QWaylandInputDevice::Pointer::pointer_enter()` stores that in
   `mEnterSerial`. `updateCursor()` starts with `if (mEnterSerial == 0)
   return;`, so it never loads the theme's cursor or calls
   `wl_pointer.set_cursor`. Motion events do not create a cursor surface.
5. A monitor hotplug (or any re-enter with a real serial) breaks the deadlock,
   which is why the cursor appeared after replugging a monitor upstream.

The greeter's own theme and environment were correct throughout. The missing
piece was a valid Wayland enter serial for a pointer that binds late.

## The fix

`patches/weston-pointer-enter-serial.patch` changes `seat_get_pointer()` in
`libweston/input.c`:

```c
if (pointer->focus_serial == 0)
    pointer->focus_serial =
        wl_display_next_serial(pointer->seat->compositor->wl_display);

wl_pointer_send_enter(cr, pointer->focus_serial, ...);
```

The serial is generated once for the synthetic enter and stored back, so the
client's subsequent `set_cursor` passes weston's serial check in
`pointer_set_cursor()`.

`modules/features/sddm/default.nix` carries an overlay that applies the patch
to `pkgs.weston`; the SDDM module uses that package for the compositor. The
theme/`XCURSOR_PATH` settings stay — they are what lets Qt send the correct
cursor once it has a serial. `modules/checks/sddm-cursor` now fails if the
patch disappears from `pkgs.weston.patches`, so a nixpkgs bump cannot silently
drop the workaround.

The patch is a workaround, not an upstream fix. If weston or Qt starts sending
or accepting a real serial for this path, remove the patch, the overlay, and
the check clause.

## Verification

- `nixos-rebuild build --flake .#portable` produced a system whose
  `/etc/sddm.conf.d/00-nixos.conf` points at the patched weston
  (`/nix/store/nlq78…-weston-15.0.1/bin/weston` at the time).
- `nix build .#checks.x86_64-linux.sddm-cursor` passes.
- The real greeter showed the cursor after the next reboot; the user confirmed
  the fix on 2026-12-02.

In the captured boot the seat added the pointer a few seconds after the
greeter mapped, so the cursor cannot appear before the pointer device exists.
With the patch it appears on first pointer movement instead of never. If the
pointer capability is available earlier on another boot, even that short gap
goes away.

## If it regresses

1. Confirm the running greeter uses the patched weston:
   `grep CompositorCommand /etc/sddm.conf.d/00-nixos.conf`, and
   `nix log <weston.drv>` should show
   `applying patch .../weston-pointer-enter-serial.patch`.
2. Run the check: `nix build .#checks.x86_64-linux.sddm-cursor`.
3. Re-capture with `WAYLAND_DEBUG=1` (the temporary conf above) and look for
   a nonzero `wl_pointer.enter` followed by `wl_pointer.set_cursor`. A zero
   enter serial means the patch is missing or the code moved.
4. Do not reintroduce `[shell] cursor-theme` in `weston.ini`, and do not move
   `XCURSOR_THEME`/`XCURSOR_PATH` onto the compositor command; both reach the
   wrong process.
