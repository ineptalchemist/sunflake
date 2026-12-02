# Patches

Unified diffs against the packages named in the table. Each is applied by the
module that consumes the package, and `patchPhase` applies every file with
`-p1` inside the unpacked source root.

| patch | applied to | what it does |
| --- | --- | --- |
| `caelestia-wallpaper-list.patch` | the shell | shows both wallpapers when the launcher has exactly two |
| `weston-pointer-enter-serial.patch` | weston (SDDM greeter compositor) | gives a late-bound `wl_pointer` a real enter serial, so QtWayland sets the greeter cursor |

## caelestia-wallpaper-list.patch

Applied in `../home/caelestia.nix` by overriding
`programs.caelestia.package`.

`WallpaperList.qml` collapses an even number of cards to an odd one so the
current card stays centred on its `PathView`. With exactly two wallpapers that
rule reduced the drawer to a single card: the second was laid out at a negative
x, off the view. The patch returns 2 for that case and widens
`preferredHighlightBegin/End` to 0.25/0.75, which is where the pair sits. Odd
counts are untouched.

Only the outer shell derivation needs the patch — the QML is installed by it,
not by `plugin` or `extras`, so no C++ rebuild is involved.

## weston-pointer-enter-serial.patch

Applied in `../modules/features/sddm/default.nix` by overriding
`pkgs.weston`.

The SDDM Wayland greeter is a Qt6 client of weston's kiosk shell. On this
laptop weston starts the greeter before the seat has a pointer: the first
`wl_seat.capabilities` is keyboard+touch, and the pointer capability arrives
about five seconds later. By then the greeter's fullscreen surface already has
pointer focus, but the client had no `wl_pointer` when focus was set, so
`weston_pointer_set_focus()` never assigned `pointer->focus_serial`. When Qt
finally binds `wl_pointer`, `seat_get_pointer()` synthesises an enter using
that still-zero serial:

```text
wl_pointer#32.enter(0, wl_surface#22, ...)
```

QtWayland stores that in `mEnterSerial`, and `updateCursor()` returns early
when it is 0. The greeter therefore never calls `wl_pointer.set_cursor` — the
cursor theme and `XCURSOR_PATH` are correct, but there is no cursor surface for
weston to draw. Motion events do not create one. A monitor hotplug or a
re-enter with a real serial fixes it temporarily, which is the upstream symptom
in [sddm#2214](https://github.com/sddm/sddm/issues/2214).

The patch generates a serial with `wl_display_next_serial()` for that synthetic
enter, and stores it in `pointer->focus_serial` so the client's subsequent
`set_cursor` passes weston's serial check. The env-based cursor configuration in
`modules/features/sddm` is still required; this patch only makes it reach the
compositor.

## Re-applying the Caelestia patch after `nix flake update`

Upstream moves, so a patch can stop applying — the build fails at
`patchPhase`, not at evaluation. Get upstream's source at the new locked rev:

```sh
src=$(nix eval --raw --impure --expr \
  '(builtins.getFlake (toString ./.)).inputs.caelestia.packages.x86_64-linux.with-cli.src')
```

Diff pristine upstream against the edited copy:

```sh
cd /tmp/opencode
repo=/home/user/Projects/sunflake
f=modules/launcher/WallpaperList.qml
rm -rf orig new
mkdir -p "orig/$(dirname "$f")" "new/$(dirname "$f")"
cp "$src/$f" "orig/$f"
cp "$src/$f" "new/$f"
# ... edit new/$f, then:
diff -u "orig/$f" "new/$f" | sed -e "1s|.*|--- a/$f|" -e "2s|.*|+++ b/$f|" \
  > "$repo/patches/caelestia-wallpaper-list.patch"
```

The `sed` rewrites the `---`/`+++` headers to `a/`-relative paths: `diff` emits
the `/tmp/opencode/orig` and `new` prefixes, and `patchPhase` applies with `-p1`
inside the unpacked source root, so paths must be relative to that root or
nothing matches.

## Re-applying the weston patch after a nixpkgs bump

The hunk is in `libweston/input.c`, in `seat_get_pointer()`. Get the source the
pinned nixpkgs uses:

```sh
src=$(nix eval --raw --impure --expr \
  '(builtins.getFlake (toString ./.)).nixosConfigurations.portable.pkgs.weston.src')
```

Copy `$src/libweston/input.c`, add the `focus_serial` block after the
`weston_coord_global_to_surface()` call, and regenerate the diff with the same
`a/`-relative headers. Then build the host and confirm the patched source is
what SDDM's compositor uses, rather than trusting a green evaluation:

```sh
nix build .#nixosConfigurations.portable.config.system.build.toplevel
```

## Verifying

Build the patched package and check that the change is in the installed output,
rather than trusting a green build:

```sh
out=$(nix build --no-link --print-out-paths --impure --expr \
  'let f = builtins.getFlake (toString ./.); in
   f.nixosConfigurations.portable.pkgs.weston')
```

For the weston patch, the useful proof is the real greeter trace: run it with
`WAYLAND_DEBUG=1` in `GreeterEnvironment` and look for a nonzero
`wl_pointer.enter` followed by `wl_pointer.set_cursor`. A build alone cannot see
the race.
