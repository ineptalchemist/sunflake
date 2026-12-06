# Hardware support shared by the hosts: firmware and microcode, nothing
# machine-specific (GPUs and their drivers live in modules/hosts/*).
{ ... }: {
  flake.nixosModules.hardware = { ... }: {
    key = "sunflake:hardware";

    # Redistributable firmware blobs — wifi, bluetooth, GPUs, NICs. Without
    # this a lot of laptop and desktop hardware simply has no driver.
    hardware.enableRedistributableFirmware = true;

    # Firmware updates through LVFS. `fwupdmgr` is the CLI; this tree has no
    # GNOME Software to front it. Firmware is machine state, not a Nix
    # generation, so read the release notes before applying a UEFI update.
    services.fwupd.enable = true;

    # The default set is only { ext4, vfat }, and nothing warns or errors if a
    # declared filesystem is missing from it — the per-filesystem modules just
    # stay off, so the filesystem has no tools and possibly no module once the
    # system is up. The real disk layout is not known until
    # `nixos-generate-config` runs on each machine, so carry the usual
    # suspects up front. ext4 and vfat are listed explicitly so that this
    # definition cannot narrow the default. exfat and ntfs are included for
    # removable media (SD cards, USB sticks, external drives): NixOS's
    # per-filesystem modules pull `exfatprogs` and `ntfs3g` into
    # `system.fsPackages`, which is what GNOME Disks / udisks2 and Thunar need
    # to format, check and mount them. Deliberately not included: cifs
    # (network shares) and zfs (needs its own package and `networking.hostId`)
    # — add per host if a machine needs them.
    boot.supportedFilesystems = [
      "ext2"
      "ext3"
      "ext4"
      "btrfs"
      "xfs"
      "f2fs"
      "vfat"
      "exfat"
      "ntfs"
    ];
  };
}
