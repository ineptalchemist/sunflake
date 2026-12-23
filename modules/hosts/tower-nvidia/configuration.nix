# `tower-nvidia` — the NVIDIA desktop. Exposed as `flake.nixosModules.towerNvidiaConfiguration`,
# which the host's default.nix imports by name.
{ ... }: {
  flake.nixosModules.towerNvidiaConfiguration = { pkgs, ... }: {
    key = "sunflake:towerNvidiaConfiguration";

    imports = [
      ./_hardware-configuration.nix
      ./_disko.nix
    ];

    # --- Identity
    networking.hostName = "tower-nvidia";
    # Timezone is managed dynamically by `services.automatic-timezoned`
    # (modules/system/session); setting `time.timeZone` here without mkDefault
    # would conflict with `automatic-timezoned`'s `time.timeZone = null`.

    # --- Users
    # The one account, as on every host; no password is committed (README).
    # A different installer name must be changed in every file that names it.
    users.users.user = {
      isNormalUser = true;
      # Pin the UID: srt and rootbuddy need /run/user/<uid>, and the install
      # runbook chowns the copied repo to 1001:100.
      uid = 1001;
      # wheel: sudo · networkmanager: connections · video/render: GPU and
      # backlight · input: input devices, for key/backlight tooling.
      extraGroups = [
        "wheel"
        "networkmanager"
        "video"
        "render"
        "input"
      ];
    };

    # --- Storage
    # disko (./_disko.nix) owns the partitions, the LUKS devices and every
    # fileSystems entry.
    #
    # A fresh btrfs root mounts at 0755 root:root, which the buddy could read.
    # tmpfiles runs after local-fs, so this adjusts the *mounted* vault root to
    # 0700 user:users (the mode persists in the filesystem afterwards).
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

    # --- GPU
    # RTX 3070 Ti (Ampere); the open modules need Turing or newer. Unfree —
    # core allows them by name.
    services.xserver.videoDrivers = [ "nvidia" ];
    hardware.nvidia = {
      modesetting.enable = true; # required for Wayland
      open = true;
    };

    # VA-API hardware decode over NVDEC (Firefox/Zen, mpv). `vainfo` is the
    # check: LIBVA_DRIVER_NAME=nvidia vainfo.
    hardware.graphics.extraPackages = [ pkgs.nvidia-vaapi-driver ];
    environment.systemPackages = [ pkgs.libva-utils ];
  };
}
