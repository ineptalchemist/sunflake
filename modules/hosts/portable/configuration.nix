# `portable` — the laptop.
{ ... }: {
  flake.nixosModules.portableConfiguration = { pkgs, ... }: {
    key = "sunflake:portableConfiguration";

    imports = [
      ./_hardware-configuration.nix
      ./_disko.nix
    ];

    # --- Identity
    networking.hostName = "portable";
    # Timezone is managed dynamically by `services.automatic-timezoned`
    # (modules/system/session); setting `time.timeZone` here without mkDefault
    # would conflict with `automatic-timezoned`'s `time.timeZone = null`.

    # --- Users
    # The one account, as on every host; no password is committed (README).
    # A different installer name must be changed in every file that names it.
    users.users.user = {
      isNormalUser = true;
      # Pin the UID: the srt settings need /run/user/<uid> to mask the session
      # bus, and NixOS otherwise assigns it at activation time.
      uid = 1001;
      # Subordinate UID/GID ranges for rootless Podman user namespaces.
      autoSubUidGidRange = true;
      extraGroups = [
        "wheel"
        "networkmanager"
        "video"
        "render"
        "input"
      ];
    };

    # --- Secrets
    # The ciphertext lives in the repo; the age key is on root at
    # /var/lib/sops-nix/key.txt. The sops module reads the password hashes from
    # this file and makes `users.mutableUsers = false` the source of truth.
    sops.defaultSopsFile = ../../../secrets/portable.yaml;

    # --- Storage
    # disko (./_disko.nix) owns the partitions, the LUKS devices and every
    # fileSystems entry.
    #
    # No `reusePassphrases`: systemd stage 1 is the 26.05 default (and required
    # for TPM2 later) and the option has no effect there — it trips an
    # assertion. Only `cryptroot` prompts at boot; the vault is noauto
    # (modules/system/storage) and is unlocked on demand with its own
    # passphrase: sudo systemctl start systemd-cryptsetup@vault.service && sudo
    # mount /data.

    # A fresh btrfs root mounts at 0755 root:root, which the buddy could read.
    # tmpfiles runs after local-fs, so this adjusts the *mounted* vault root to
    # 0700 user:users (the mode persists in the filesystem afterwards). The
    # group is `users`, not `user`: `isNormalUser` gives the account the primary
    # group `users`, and an unknown group makes systemd-tmpfiles skip the line.
    systemd.tmpfiles.rules = [ "d /data 0700 user users -" ];

    # Snapshots for data only: NixOS generations own `/`, so snapper is scoped
    # to the human home and the agent workspace. Count-based retention; no
    # qgroups (SPACE_LIMIT unset). The `.snapshots` subvolumes come from disko.
    services.snapper = {
      snapshotInterval = "hourly";
      cleanupInterval = "1d";
      configs = {
        home = {
          SUBVOLUME = "/home";
          FSTYPE = "btrfs";
          ALLOW_USERS = [ "user" ];
          TIMELINE_CREATE = true;
          TIMELINE_CLEANUP = true;
          TIMELINE_LIMIT_HOURLY = 24;
          TIMELINE_LIMIT_DAILY = 7;
          TIMELINE_LIMIT_WEEKLY = 4;
          TIMELINE_LIMIT_MONTHLY = 0;
          TIMELINE_LIMIT_YEARLY = 0;
        };
        agents = {
          SUBVOLUME = "/agents";
          FSTYPE = "btrfs";
          ALLOW_USERS = [ "user" ];
          TIMELINE_CREATE = true;
          TIMELINE_CLEANUP = true;
          TIMELINE_LIMIT_HOURLY = 24;
          TIMELINE_LIMIT_DAILY = 7;
          TIMELINE_LIMIT_WEEKLY = 4;
          TIMELINE_LIMIT_MONTHLY = 0;
          TIMELINE_LIMIT_YEARLY = 0;
        };
      };
    };

    # --- Laptop specifics
    # Battery, backlight and power profiles come from modules/system/power.
    #
    # LG exposes its battery-care limit at this platform attribute. It accepts
    # 80 or 100; 90 is rejected with EINVAL. 80 is the only reduced setting, and
    # 100 is no limit. Also update the generic power-supply view when the
    # firmware accepts it; the LG attribute is the one that always exists.
    systemd.services.battery-charge-limit = {
      description = "Limit battery charge to 80%";
      wantedBy = [ "multi-user.target" ];
      unitConfig.ConditionPathExists = "/sys/devices/platform/lg-laptop/battery_care_limit";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${pkgs.writeShellScript "battery-charge-limit" ''
          set -euo pipefail
          echo 80 > /sys/devices/platform/lg-laptop/battery_care_limit
          echo 80 > /sys/class/power_supply/BAT0/charge_control_end_threshold 2>/dev/null || true
        ''}";
      };
    };

    # The shared maintenance module monitors autodetected disks. This host has
    # exactly one NVMe, so name it explicitly and schedule the standard short
    # daily / long weekly self-tests; smartd logs the results to the journal.
    services.smartd = {
      autodetect = false;
      devices = [
        {
          device = "/dev/nvme0n1";
          options = "-d nvme -a -s (S/../.././02|L/../../7/04)";
        }
      ];
    };

    # The iGPU is Intel Gen9+ (Iris Xe), so the iHD driver is the one for
    # VA-API decode; only a pre-Broadwell part needs intel-vaapi-driver.
    # `vainfo` is the check: LIBVA_DRIVER_NAME=iHD vainfo.
    hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
    environment.systemPackages = [ pkgs.libva-utils ];

    # The hardware config lists `thunderbolt` in the initrd and the CPU is
    # Intel: Bolt manages Thunderbolt security levels and thermald handles
    # thermal throttling. Both are daemons; neither conflicts with PPD.
    services.hardware.bolt.enable = true;
    services.thermald.enable = true;
  };
}
