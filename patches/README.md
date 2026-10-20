# Caelestia patches

Unified diffs against `github:caelestia-dots/shell`, applied in
`../home/caelestia.nix` by overriding `programs.caelestia.package`.

| patch | applied to | what it does |
| --- | --- | --- |
| `caelestia-wallpaper-list.patch` | the shell | shows both wallpapers when the launcher has exactly two |

`WallpaperList.qml` collapses an even number of cards to an odd one so the
current card stays centred on its `PathView`. With exactly two wallpapers that
rule reduced the drawer to a single card: the second was laid out at a negative
x, off the view. The patch returns 2 for that case and widens
`preferredHighlightBegin/End` to 0.25/0.75, which is where the pair sits. Odd
counts are untouched.

Only the outer shell derivation needs the patch — the QML is installed by it,
not by `plugin` or `extras`, so no C++ rebuild is involved.

## Re-applying after `nix flake update`

Upstream moves, so a patch can stop applying — the build fails at `patchPhase`,
not at evaluation. Get upstream's source at the new locked rev:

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

## Verifying

Build the patched package and check that the hunk is in the installed QML,
rather than trusting a green build:

```sh
cd /home/user/Projects/sunflake
out=$(nix build --no-link --print-out-paths --impure --expr \
  'let f = builtins.getFlake (toString ./.); in
   f.inputs.caelestia.packages.x86_64-linux.with-cli.overrideAttrs (old: {
     patches = (old.patches or []) ++ [ ./patches/caelestia-wallpaper-list.patch ];
   })')
grep -n "numItems === 2" "$out/share/caelestia-shell/modules/launcher/WallpaperList.qml"
```

Then switch and restart the shell deliberately (SUPER + CTRL + SHIFT + R); the
running instance keeps its old QML until restarted, because the service's
`X-Restart-Triggers` is deliberately empty — see `home/caelestia.nix`.
