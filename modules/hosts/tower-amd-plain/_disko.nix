# Declarative disk layout for `tower-amd-plain`.
#
# The same subvolume scheme as `tower-amd`, without encryption: one btrfs
# partition carries `@`, `@nix`, `@home`, `@home/.snapshots`, `@agents` and
# `@agents/.snapshots`. There is no vault and no /data.
#
# This host exists to run an unencrypted system on a machine whose encrypted
# boot is being debugged; `tower-amd` stays the encrypted desktop.
#
# disko owns the partition table and every `fileSystems` entry;
# `_hardware-configuration.nix` keeps only the non-storage facts. Running
# disko is destructive and belongs to the installer, never a live system.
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
            label = "sunflake-tower-amd-plain-esp";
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

          root = {
            label = "sunflake-tower-amd-plain-root";
            size = "100%";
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
      };
    };
  };
}
