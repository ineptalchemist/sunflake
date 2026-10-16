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
      extraGroups = [ "wheel" "networkmanager" ];
    };

    # --- Laptop specifics ---------------------------------------------------
    # Battery/power management, backlight keys and the model's quirks are not
    # set up yet. They belong here (or in a dedicated modules/system/power
    # module that only this host imports) once the model is known.
  };
}
