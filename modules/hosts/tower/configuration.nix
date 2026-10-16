# Machine-specific configuration for `tower` — the desktop.
#
# Everything under modules/ is a flake-parts module, so this file exposes its
# NixOS module as `flake.nixosModules.towerConfiguration`; the host's
# default.nix imports it by that name.
{ ... }: {
  flake.nixosModules.towerConfiguration = { ... }: {
    key = "sunflake:towerConfiguration";

    # Generated on the machine, then committed (this repo is private):
    #   sudo nixos-generate-config --show-hardware-config \
    #     > modules/hosts/tower/_hardware-configuration.nix
    # The underscore keeps import-tree from treating it as a flake-parts
    # module — it is imported here instead.
    imports = [ ./_hardware-configuration.nix ];

    # --- Identity -----------------------------------------------------------
    networking.hostName = "tower";
    time.timeZone = "UTC"; # override modules/system/locale's default

    # --- Users --------------------------------------------------------------
    # `oca` must be the SAME username the graphical installer created,
    # otherwise you end up with two accounts. No password is set here on
    # purpose: a committed one would land in the world-readable Nix store and
    # in git. Set it at install time with `passwd`.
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

    # --- GPU ----------------------------------------------------------------
    # NVIDIA RTX 3070 Ti (Ampere). The open kernel modules need Turing
    # (RTX 20xx / GTX 16xx) or newer — set `open = false` for anything older.
    # The nvidia packages are unfree; core allows them by name.
    services.xserver.videoDrivers = [ "nvidia" ];
    hardware.nvidia = {
      modesetting.enable = true; # required for Wayland
      open = true;
    };
  };
}
