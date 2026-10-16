# Bootloader defaults.
#
# All three hosts are assumed to be UEFI machines, so systemd-boot is the
# loader. A legacy-BIOS machine needs `boot.loader.grub` with a device
# instead — override here if that ever happens.
{ ... }: {
  flake.nixosModules.boot = { ... }: {
    key = "sunflake:boot";

    boot.loader.systemd-boot.enable = true;

    # Lets the installer write BootOrder entries to the EFI variables. Some
    # firmware (and most VMs) refuse; set false if a build errors on it.
    boot.loader.efi.canTouchEfiVariables = true;

    # boot.kernelPackages = pkgs.linuxPackages_latest;  # opt in per host
  };
}
