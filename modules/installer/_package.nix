# The installer program as a package. Underscore-prefixed so import-tree
# skips it: this is a plain derivation file, not a flake-parts module.
#
# `hostsPath` is the generated host table (modules/installer/default.nix); the
# program reads it at start-up, so the table has one source of truth.
{ pkgs, hostsPath }:
pkgs.buildGoModule {
  pname = "sunflake-install";
  version = "0.3.0";

  src = ./src;
  vendorHash = "sha256-zAmAvBQiaN/rD580AOOhXkOayDiNt1PFoxNIYHupgas=";

  ldflags = [ "-X main.hostsPath=${hostsPath}" ];

  env.CGO_ENABLED = "0";

  # Go names a `.` package from its module path's final segment (`installer`);
  # expose the command under the CLI name used by the ISO and the docs.
  postInstall = ''
    mv "$out/bin/installer" "$out/bin/sunflake-install"
  '';
}
