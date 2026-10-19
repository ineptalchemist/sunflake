# The shell draws its window border in `m3surface`, which on a `dynamic`
# scheme is the same near-black as the background — so the border is invisible
# over a dark wallpaper at any thickness. Upstream's BorderConfig has no colour
# key at all, only thickness/rounding/smoothing.
#
# This adds one: `border.color`, a scheme *token name* rather than a hex, so
# the border follows the scheme instead of freezing one wallpaper's colour into
# the repo. Two hunks in one unified diff:
#
#   plugin/src/Caelestia/Config/borderconfig.hpp   adds the CONFIG_PROPERTY
#   modules/drawers/ContentWindow.qml              resolves it, with a fallback
#
# A .patch, not two whole copied files: `patches` takes unified diffs, and
# handing it a bare file fails at patchPhase with "Only garbage was found in
# the patch input".
#
# Two patches, not one with two file hunks: each derivation gets a tree from
# lib.fileset — the plugin's holds `plugin/` and the shell's holds `modules/` —
# so one combined patch fails on whichever tree is missing the other half, with
# "1 out of 1 hunk ignored" rather than anything naming the real cause.
# Regenerate with the recipe in patches/README.md.
#
# The patch has to go on TWO derivations, and the second one is not reachable by
# just returning a `plugin` attribute. Upstream's nix/default.nix splits the
# build three ways — `extras`, `plugin` (the C++ owning BorderConfig) and the
# shell — each an independent stdenv.mkDerivation with its own `src`. The outer
# one names `plugin` in its own `let` and puts it in `buildInputs`, so
# overriding the attribute does not change what the shell links against.
#
# And patching only the shell is the failure mode to avoid: it applies the .qml
# hunk, skips the C++ one, the build *succeeds*, and `border.color` is then
# dropped at load as an unknown key — the exact symptom this is meant to fix.
# Verify by grepping the built plugin, not by whether the build passed:
#
#   grep -ao 'set_color' .../lib/qt-6/qml/Caelestia/lib/libcaelestia-config.so
#
# Cost: reapplied by hand on every `nix flake update`. If upstream ever grows
# its own border colour, delete this overlay and the setting alongside it.
#
# Takes the upstream package rather than defining an overlay on nixpkgs:
# `caelestia-shell` exists only in their flake, so there is no nixpkgs
# attribute to patch. `modules/home-manager.nix` applies this to the package
# `inputs.caelestia.homeManagerModules.default` would otherwise have used.
caelestia:
let
  pluginPatch = ./../patches/caelestia-border-color-plugin.patch;
  shellPatch = ./../patches/caelestia-border-color-shell.patch;

  patchedPlugin = (caelestia.plugin or caelestia.passthru.plugin).overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ pluginPatch ];
  });

  # Match on `name`, not `pname`: upstream's inner derivations set only `name`
  # — `pname` is unset on both `extras` and `plugin` — so a `pname` comparison
  # silently matches nothing and the swap is a no-op that still builds clean.
  swapPlugin = input: if (input.name or "") == "caelestia-qml-plugin" then patchedPlugin else input;
in
caelestia.overrideAttrs (old: {
  # The QML half.
  patches = (old.patches or [ ]) ++ [ shellPatch ];

  # The C++ half. It only reaches the shell by swapping the plugin out of
  # `buildInputs` — there the plugin is a plain build input, and `overrideAttrs`
  # is the only scope that can see `old`. Two earlier shapes both fail quietly
  # or noisily: setting `buildInputs` outside `overrideAttrs` is refused
  # ("attribute 'buildInputs' of derivation 'caelestia-shell'"), and rewriting
  # a `buildInputs` *file* at postPatch is refused too — it is an attribute,
  # not a file on disk.
  buildInputs = map swapPlugin old.buildInputs;
})
