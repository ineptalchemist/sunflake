# PLACEHOLDER — not generated from real hardware.
#
# The leading underscore is load-bearing: import-tree ignores paths containing
# `/_`, and without it this file is imported as a flake-parts module and every
# host dies on infinite recursion. Its host imports it explicitly.
#
# Regenerate on the machine before the first build — it supplies the initrd's
# availableKernelModules and the CPU microcode, neither of which is on by
# default — then commit it:
#
#   sudo nixos-generate-config --show-hardware-config \
#     > modules/hosts/tower/_hardware-configuration.nix
#
# The device paths below are invented and will not boot.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [ ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ ];
  boot.extraModulePackages = [ ];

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
