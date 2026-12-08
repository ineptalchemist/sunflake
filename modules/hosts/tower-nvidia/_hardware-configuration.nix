# PLACEHOLDER — not yet regenerated on the `tower-nvidia` hardware.
#
# The leading underscore is load-bearing: import-tree ignores paths containing
# `/_`, and without it this file is imported as a flake-parts module and every
# host dies on infinite recursion. Its host imports it explicitly.
#
# disko owns the partition table, the LUKS initrd entries, `fileSystems` and
# swap (`modules/hosts/tower-nvidia/_disko.nix`). Keep only the non-storage facts here
# (initrd modules, kernel modules, CPU microcode, hostPlatform).
#
# On the installer ISO (or after first boot), run:
#
#   nixos-generate-config --no-filesystems --show-hardware-config
#
# and merge the detected `boot.initrd.availableKernelModules`,
# `boot.kernelModules` (`kvm-intel` or `kvm-amd`), and CPU microcode
# (`hardware.cpu.<vendor>.updateMicrocode`) into this file, then commit.
#
# The initrd modules below are a common desktop baseline so the ISO install can
# boot NVMe or SATA disks before hardware regeneration.
{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "ahci"
    "usb_storage"
    "usbhid"
    "sd_mod"
  ];
  boot.initrd.kernelModules = [ ];
  boot.kernelModules = [ ];
  boot.extraModulePackages = [ ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
