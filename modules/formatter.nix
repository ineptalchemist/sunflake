# `nix fmt` — nixfmt, RFC 166 style, the formatter nixpkgs itself uses.
#
# nixfmt-tree rather than nixfmt: a bare `nix fmt` passes no arguments and plain
# nixfmt then reads empty stdin and fails. `nix fmt -- --ci` checks without
# writing.
{ inputs, ... }: {
  perSystem = { system, ... }: {
    formatter = inputs.nixpkgs.legacyPackages.${system}.nixfmt-tree;
  };
}
