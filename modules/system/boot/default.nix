# Bootloader defaults, for UEFI machines. A legacy-BIOS host needs
# `boot.loader.grub` with a device instead.
{ ... }: {
  flake.nixosModules.boot = { config, lib, ... }: {
    key = "sunflake:boot";

    boot.loader.systemd-boot.enable = true;

    # Some firmware refuses to write EFI variables; set false if a build errors
    # on it.
    boot.loader.efi.canTouchEfiVariables = true;

    # Default is `null` — keep every generation — and /boot then fills up until
    # builds fail.
    boot.loader.systemd-boot.configurationLimit = 10;

    # Weekly scrub of the btrfs pools, on hosts that actually have one. NixOS
    # asserts when `autoScrub` is enabled with an empty filesystem list, so a
    # blanket `enable = true` would fail the towers and `server`; the condition
    # makes the shared layer a no-op there until they gain btrfs.
    services.btrfs.autoScrub =
      lib.mkIf (lib.any (fs: (fs.fsType or null) == "btrfs") (lib.attrValues config.fileSystems))
        {
          enable = true;
          interval = "weekly";
        };
  };
}
