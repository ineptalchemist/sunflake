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

    # The one prompt at boot is cryptroot's, so its policy is explicit rather
    # than systemd's defaults. Both are crypttab(5) options, passed to
    # systemd-cryptsetup by the generated unit:
    #
    #   timeout=0  no time limit on entering the passphrase (0 = wait
    #              indefinitely). Already the default, but stated so a later
    #              `timeout=` anywhere, or a changed default, cannot silently
    #              start racing a long passphrase.
    #   tries=0    keep asking (0 = indefinitely; the default gives up after
    #              3). A mistyped passphrase must never cost the boot: the
    #              stage-1 emergency shell is locked (root has no password in
    #              the initrd), so giving up means a power cycle. Each try is a
    #              full LUKS KDF pass, so this is not a practical brute-force
    #              shortcut -- and whoever is at the console can reboot anyway.
    #
    # The device wait and the service are already unbounded: the cryptsetup
    # generator writes TimeoutSec=infinity on the unit and JobTimeoutSec=infinity
    # on dev-mapper-cryptroot.device. modules/checks/luks-prompt pins all of it.
    boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = [
      "timeout=0"
      "tries=0"
    ];

    boot.initrd.luks.devices.vault.crypttabExtraOpts = lib.mkForce [ "noauto" ];
    fileSystems."/data".options = lib.mkForce [
      "compress=zstd"
      "noatime"
      "noauto"
    ];
  };
}
