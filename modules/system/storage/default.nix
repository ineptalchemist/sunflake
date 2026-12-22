# Storage policy shared by every host that has an encrypted vault.
#
# The vault carries only /data -- never /, /nix, /home or /agents -- so stage 1
# does not need it. Unlocking it at boot buys nothing and costs a second
# passphrase prompt racing cryptroot's on one console; when they race, a right
# passphrase typed into the wrong prompt fails the boot. disko registers every
# LUKS device it declares for the initrd, so the exclusion lives here rather
# than in each host's _disko.nix.
#
# `noauto` is crypttab's "define the unit, do not start it at boot"; /data is
# noauto for the same reason, so nothing pulls the vault in. Unlock on demand:
#
#   sudo systemctl start systemd-cryptsetup@vault.service && sudo mount /data
#
# Close it again with `sudo umount /data && sudo systemctl stop
# systemd-cryptsetup@vault.service`. Nothing may depend on /data during boot --
# the sops keys deliberately do not live there (modules/features/sops).
#
# modules/checks/drift fails the build if a host misses this.
{ ... }:
{
  flake.nixosModules.storage = { config, lib, ... }: {
    key = "sunflake:storage";

    boot.initrd.luks.devices.vault.crypttabExtraOpts = lib.mkForce [ "noauto" ];
    fileSystems."/data".options = lib.mkForce [
      "compress=zstd"
      "noatime"
      "noauto"
    ];
  };
}
