# Declarative disk layout for `tower-nvidia`.
#
# Mirrors `portable`'s layout: one LUKS + btrfs pool with subvolumes (`@`,
# `@nix`, `@home`, `@home/.snapshots`, `@agents`, `@agents/.snapshots`), plus a
# separate encrypted vault at `/data`.
#
# disko owns the partition table, the LUKS devices and every `fileSystems`
# entry; `_hardware-configuration.nix` keeps only the non-storage facts
# (initrd modules, microcode, hostPlatform). Running disko is destructive and
# belongs to the installer, never a live system:
#
#   sudo disko --mode destroy,format,mount modules/hosts/tower-nvidia/_disko.nix
#
# Confirm the target device with `lsblk` before running disko: if the internal
# disk is SATA (`/dev/sda`) or a different NVMe, override `disko.devices.disk.main.device`
# (or edit this file in a writable copy of the repo on the installer).
#
# `cryptroot` uses `end = "-128G"` so the layout adapts to any disk larger than
# ~150 GiB, leaving 128 GiB at the end for `vault`.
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
            label = "sunflake-tower-nvidia-esp";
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
            label = "sunflake-tower-nvidia-cryptroot";
            end = "-128G";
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
            label = "sunflake-tower-nvidia-vault";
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
