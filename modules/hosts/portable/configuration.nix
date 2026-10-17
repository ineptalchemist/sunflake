# `portable` — the laptop.
{ ... }: {
  flake.nixosModules.portableConfiguration = { ... }: {
    key = "sunflake:portableConfiguration";

    imports = [ ./_hardware-configuration.nix ];

    # --- Identity
    networking.hostName = "portable";
    time.timeZone = "UTC";

    # --- Users
    # The one account, as on every host; no password is committed (README).
    # A different installer name must be changed in every file that names it.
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
