# `tower-amd-plain` — the AMD desktop without disk encryption. Exposed as
# `flake.nixosModules.towerAmdPlainConfiguration`,
# which the host's default.nix imports by name.
{ ... }: {
  flake.nixosModules.towerAmdPlainConfiguration = { pkgs, ... }: {
    key = "sunflake:towerAmdPlainConfiguration";

    imports = [
      ./_hardware-configuration.nix
      ./_disko.nix
    ];

    # --- Identity
    networking.hostName = "tower-amd-plain";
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
    # disko (./_disko.nix) owns the partitions and every fileSystems entry.
    # No LUKS and no vault: modules/system/storage/plain.nix owns that policy.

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
    # The kernel's amdgpu driver and Mesa provide the Wayland/OpenGL stack.
    # The exact model is detected at install time; VA-API is available through
    # Mesa where the GPU supports it.
    services.xserver.videoDrivers = [ "amdgpu" ];
    environment.systemPackages = [ pkgs.libva-utils ];

    # --- Remote access
    # Key-only. Turning off PasswordAuthentication alone is not enough:
    # KbdInteractiveAuthentication is a second password route while UsePAM is
    # on, which is the default.
    services.openssh.enable = true;
    services.openssh.settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };
    networking.firewall.allowedTCPPorts = [ 22 ];
    users.users.user.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFL9C2IOXVYkxvICGwcatbf6rWOVZlNIyF/USiRK9qQc workstation"
      # Temporary, for the agent's throwaway key during setup. Remove it.
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICO+FPIuEyGCW/oxfkgJIyjpukwnsw1wgQ7pp4jdNDbE tower-temp"
    ];
  };
}
