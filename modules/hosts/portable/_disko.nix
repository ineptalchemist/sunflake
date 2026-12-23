# Declarative disk layout for `portable` (nvme0n1, 953.9 GiB).
#
# disko owns the partition table, the LUKS devices and every `fileSystems`
# entry; `_hardware-configuration.nix` keeps only the non-storage facts
# (initrd modules, microcode, hostPlatform). Running disko is destructive and
# belongs to the installer, never a live system:
#
#   sudo disko --mode disko modules/hosts/portable/_disko.nix
#
# Passphrases: enter the root passphrase for `cryptroot`, then a passphrase for
# `vault` — the same one if you like; the two devices are independent (systemd
# stage 1 does not reuse passphrases).
#
# Every GPT partition label is unique to this host. Disko's default
# `disk-main-*` labels collide across installed disks, and /boot mounted via
# the global /dev/disk/by-partlabel namespace can silently resolve to another
# install's ESP.
{
  disko.devices = {
    disk.main = {
      type = "disk";
      device = "/dev/nvme0n1";
      content = {
        type = "gpt";
        partitions = {
          ESP = {
            label = "sunflake-portable-esp";
            size = "1G";
            type = "EF00";
            content = {
              type = "filesystem";
              format = "vfat";
              mountpoint = "/boot";
              mountOptions = [
                "fmask=0077"
                "dmask=0077"
              ];
            };
          };

          cryptroot = {
            label = "sunflake-portable-cryptroot";
            size = "824G";
            content = {
              type = "luks";
              name = "cryptroot";
              settings.allowDiscards = true;
              content = {
                type = "btrfs";
                extraArgs = [ "-f" ];
                subvolumes = {
                  "@" = {
                    mountpoint = "/";
                    mountOptions = [
                      "compress=zstd"
                      "noatime"
                    ];
                  };
                  "@nix" = {
                    mountpoint = "/nix";
                    mountOptions = [
                      "compress=zstd"
                      "noatime"
                    ];
                  };
                  "@home" = {
                    mountpoint = "/home";
                    mountOptions = [
                      "compress=zstd"
                      "noatime"
                    ];
                  };
                  # snapper requires a `.snapshots` subvolume inside each
                  # configured subvolume; no mountpoint, so disko creates it
                  # without mounting it.
                  "@home/.snapshots" = { };
                  "@agents" = {
                    mountpoint = "/agents";
                    mountOptions = [
                      "compress=zstd"
                      "noatime"
                    ];
                  };
                  "@agents/.snapshots" = { };
                };
              };
            };
          };

          vault = {
            label = "sunflake-portable-vault";
            size = "100%";
            content = {
              type = "luks";
              name = "vault";
              # allowDiscards deliberately unset: TRIM leaks which blocks are
              # in use. The root pool enables it for SSD hygiene; the vault
              # trades that for less metadata leakage.
              content = {
                type = "filesystem";
                format = "btrfs";
                mountpoint = "/data";
                mountOptions = [
                  "compress=zstd"
                  "noatime"
                ];
              };
            };
          };
        };
      };
    };
  };
}
