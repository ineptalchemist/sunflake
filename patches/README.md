# Caelestia patches

Unified diffs against `github:caelestia-dots/shell`, applied by the wrapper in
`../overlays/`. One concern, split across the two derivations upstream builds.

| patch | applied to | what it does |
| --- | --- | --- |
| `caelestia-border-color-plugin.patch` | `plugin` | adds `border.color` to `BorderConfig` (C++) |
| `caelestia-border-color-shell.patch` | the shell | resolves that key in `ContentWindow.qml` |

They are two files because upstream's `nix/default.nix` builds three
derivations — `extras`, `plugin` (which owns `BorderConfig`) and the shell —
each with its own `src` from `lib.fileset`. One combined patch fails on
whichever tree is missing the other half, reporting only "1 out of 1 hunk
ignored".

## Re-applying after `nix flake update`

Upstream moves, so a patch can stop applying — the build fails at `patchPhase`,
not at evaluation. Get upstream's source at the new locked rev:

```sh
src=$(nix eval --raw --impure --expr \
  '(builtins.getFlake (toString ./.)).inputs.caelestia.packages.x86_64-linux.with-cli.src')
```

Then diff pristine upstream against your edited copy, one file per patch:

```sh
cd /tmp/opencode
repo=/home/user/Projects/sunflake
rm -rf orig new

# plugin patch
f=plugin/src/Caelestia/Config/borderconfig.hpp
mkdir -p "orig/$(dirname "$f")" "new/$(dirname "$f")"
cp "$src/$f" "orig/$f"
# ... edit new/$f, then:
diff -u "orig/$f" "new/$f" | sed -e "1s|.*|--- a/$f|" -e "2s|.*|+++ b/$f|" \
  > "$repo/patches/caelestia-border-color-plugin.patch"

# shell patch — same shape, f=modules/drawers/ContentWindow.qml,
# writing caelestia-border-color-shell.patch
```

The `sed` rewrites the `---`/`+++` headers to `a/`-relative paths: `diff`
emits the `/tmp/opencode/orig` and `new` prefixes, and `patchPhase` applies with
`-p1` inside the unpacked source root, so paths must be relative to that root
or nothing matches.

## Verifying

A green build is **not** sufficient — patching only the shell skips the C++
hunk, compiles fine, and drops `border.color` at load as an unknown key, which
looks exactly like the bug the patch exists to fix. Check the C++ registered:

```sh
cd /home/user/Projects/sunflake
nix build --no-link --print-out-paths --impure --expr \
  'let f = builtins.getFlake (toString ./.);
   in f.homeConfigurations."user@portable".config.programs.caelestia.package'
grep -aoE 'BorderConfig9set_colorERK' \
  /nix/store/*caelestia-qml-plugin/lib/qt-6/qml/Caelestia/lib/libcaelestia-config.so
```

That must match. Then confirm the shell actually links *that* plugin — the
`passthru.plugin` attribute keeps pointing at the unpatched one, so read the
closure instead:

```sh
nix-store -q --references /nix/store/*caelestia-shell-1.0.0 | grep qml-plugin
```

It must be the same store path the grep above resolved against.