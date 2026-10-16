# The formatter that `nix fmt` runs.
#
# nixfmt is the official formatter — RFC 166 style, maintained by the Nix team
# and used by nixpkgs itself, so anything copied out of nixpkgs stays formatted.
# alejandra was the alternative and is what Caelestia's own flake uses; matching
# a dependency's formatter buys nothing here, since we never format their code.
#
# `nixfmt-tree`, not `nixfmt`, is what is installed as the formatter: a bare
# `nix fmt` passes no arguments, and plain nixfmt then reads empty stdin and
# fails. nixfmt-tree is the wrapper that walks the tree instead — the thing
# nixfmt's own deprecation notice points at ("Passing directories or non-Nix
# files … is deprecated"). So `nix fmt` formats the tree, and
# `nix fmt -- --ci` (< treefmt's --fail-on-change) exits non-zero if anything
# needs formatting. Verified both ways: 1 on a misformatted tree, 0 when clean.
{ inputs, ... }: {
  perSystem = { system, ... }: {
    # Reached through inputs rather than a `pkgs` argument: flake-parts does
    # not provide `pkgs` to perSystem unless something defines it, and the
    # existing perSystem block in modules/home-manager.nix is written the same
    # way.
    formatter = inputs.nixpkgs.legacyPackages.${system}.nixfmt-tree;
  };
}
