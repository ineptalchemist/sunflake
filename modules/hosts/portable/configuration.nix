# `portable` — the laptop.
{ ... }: {
  flake.nixosModules.portableConfiguration = { ... }: {
    key = "sunflake:portableConfiguration";

    imports = [ ./_hardware-configuration.nix ];

    # --- Identity
    networking.hostName = "portable";
    time.timeZone = "UTC";

    # --- Users
    # Must match the installer's account; no password is committed (README).
    users.users.user = {
      isNormalUser = true;
      extraGroups = [
        "wheel"
        "networkmanager"
        "video"
        "render"
        "input"
      ];
    };

    # --- Laptop specifics
    # Battery, backlight and power profiles come from modules/system/power.
    # Hardware video decode is per-GPU and unset — an Intel Gen9+ iGPU wants
    # `hardware.graphics.extraPackages = [ pkgs.intel-media-driver ]`.
  };
}
