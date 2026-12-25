# Android debugging: `adb` and `fastboot` on the system.
#
# The old `programs.adb.enable` option no longer exists in this nixpkgs —
# using it throws, with the reason: systemd 258 tags Android devices for
# uaccess itself, so NixOS removed the option, its udev-rules wiring and the
# `adbusers` group with it (nixpkgs rename.nix, 2025-11-29). What is left to
# declare is the package: device access follows for whoever is logged into
# the seat, so there is no group to join and no entry in the drift check's
# desktop-group invariant.
{ ... }: {
  flake.nixosModules.android = { pkgs, ... }: {
    key = "sunflake:android";

    environment.systemPackages = [ pkgs.android-tools ];
  };
}
