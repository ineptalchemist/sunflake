# `tower` — the desktop. Exposed as `flake.nixosModules.towerConfiguration`,
# which the host's default.nix imports by name.
{ ... }: {
  flake.nixosModules.towerConfiguration = { ... }: {
    key = "sunflake:towerConfiguration";

    imports = [ ./_hardware-configuration.nix ];

    # --- Identity
    networking.hostName = "tower";
    time.timeZone = "UTC"; # override modules/system/locale's default

    # --- Users
    # The one account, as on every host; no password is committed (README).
    # A different installer name must be changed in every file that names it.
    users.users.user = {
      isNormalUser = true;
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

    # --- GPU
    # RTX 3070 Ti (Ampere); the open modules need Turing or newer. Unfree —
    # core allows them by name.
    services.xserver.videoDrivers = [ "nvidia" ];
    hardware.nvidia = {
      modesetting.enable = true; # required for Wayland
      open = true;
    };
  };
}
