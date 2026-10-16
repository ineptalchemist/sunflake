# Machine-specific configuration for `portable` — the laptop.
{ ... }: {
  flake.nixosModules.portableConfiguration = { ... }: {
    key = "sunflake:portableConfiguration";

    # Generated on the machine, then committed:
    #   sudo nixos-generate-config --show-hardware-config \
    #     > modules/hosts/portable/_hardware-configuration.nix
    imports = [ ./_hardware-configuration.nix ];

    # --- Identity -----------------------------------------------------------
    networking.hostName = "portable";
    time.timeZone = "UTC";

    # --- Users --------------------------------------------------------------
    # Must match the account the installer created (see tower's comment on
    # why no password is committed here).
    users.users.oca = {
      isNormalUser = true;
      # wheel: sudo. networkmanager: manage connections without becoming root.
      # video/render: the GPU and the backlight control. input: reading input
      # devices directly, which some key/backlight tooling needs.
      extraGroups = [
        "wheel"
        "networkmanager"
        "video"
        "render"
        "input"
      ];
    };

    # --- Laptop specifics ---------------------------------------------------
    # Battery, backlight and power profiles come from `modules/system/power`,
    # which only this host imports. Hardware video decode is per-GPU and not
    # set yet — an Intel Gen9+ iGPU (what Grams have) wants:
    #   hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
    # Add it once the machine is in hand; it is dead weight on anything else.
  };
}
