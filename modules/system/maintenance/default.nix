# Periodic system health and housekeeping.
#
# `smartd` reads SMART data and logs changes to the journal. Autodetection
# keeps this module host-agnostic; self-tests are deliberately not scheduled
# here because NVMe self-test support varies by firmware. Add a per-host
# `services.smartd.devices` entry after verifying `smartctl -t short`.
#
# The journal is capped explicitly: systemd's percentage defaults can grow to
# several gigabytes on a large root, and this tree has no log archive to keep.
{ ... }:
{
  flake.nixosModules.maintenance = { ... }: {
    key = "sunflake:maintenance";

    services.smartd = {
      enable = true;
      defaults.autodetected = "-a";
    };

    services.journald.extraConfig = ''
      SystemMaxUse=1G
      SystemMaxFileSize=100M
      RuntimeMaxUse=256M
      MaxRetentionSec=30d
    '';
  };
}
