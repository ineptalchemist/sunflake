# PLACEHOLDER — not generated from real hardware.
#
# The leading underscore is not cosmetic. import-tree auto-imports every .nix
# file under modules/ as a flake-parts module, and this file is a plain NixOS
# module — evaluated that way it would ask for `modulesPath`/`pkgs`, which do
# not exist in the flake-parts argument set, and die on infinite recursion.
# import-tree ignores any path containing `/_`, so the underscore keeps it out
# of the tree while the host's configuration.nix imports it explicitly.
#
# This is where `nixos-generate-config` output belongs. The stub exists so the
# module tree can be evaluated on a machine that is not the host. Every device
# path below is invented and WILL fail to boot: regenerate on the real machine
# before the first build —
#
#   sudo nixos-generate-config --show-hardware-config \
#     > modules/hosts/tower/_hardware-configuration.nix
#
# Keep it afterwards: it is machine-specific and belongs in version control
# (this repo is private). Re-run generate-config after a hardware change rather
# than editing it by hand.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:

{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  # nixos-generate-config fills these in. Without the right modules the initrd
  # cannot reach the root filesystem, so an empty list only evaluates — it does
  # not boot.
  boot.initrd.availableKernelModules = [ ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ ];
  boot.extraModulePackages = [ ];

  # Invented placeholder targets — see the header.
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/ESP";
    fsType = "vfat";
  };

  swapDevices = [ ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
