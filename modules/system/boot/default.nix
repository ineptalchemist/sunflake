# Bootloader defaults, for UEFI machines. A legacy-BIOS host needs
# `boot.loader.grub` with a device instead.
{ ... }: {
  flake.nixosModules.boot = { ... }: {
    key = "sunflake:boot";

    boot.loader.systemd-boot.enable = true;

    # Some firmware refuses to write EFI variables; set false if a build errors
    # on it.
    boot.loader.efi.canTouchEfiVariables = true;

    # Default is `null` — keep every generation — and /boot then fills up until
    # builds fail.
    boot.loader.systemd-boot.configurationLimit = 10;
  };
}
