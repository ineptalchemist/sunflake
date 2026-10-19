# The system side of a graphical session: what a Wayland compositor expects to
# find already running. The compositor itself is a feature module.
{ ... }: {
  flake.nixosModules.session = { pkgs, ... }: {
    key = "sunflake:session";

    # Trap: since xdg-desktop-portal 1.17 the backend is not chosen by filename
    # order — without an explicit config the portals do not work, and nixpkgs
    # warns at evaluation. `common` is the fallback; the compositor adds its own
    # per-desktop entry.
    xdg.portal = {
      enable = true;
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      config.common.default = [ "gtk" ];
    };

    programs.dconf.enable = true; # GTK apps forget their settings without it
    services.gnome.gnome-keyring.enable = true; # secret service (browsers, git)
    services.udisks2.enable = true; # removable media as a normal user

    # What makes a GTK file manager functional: trash and remote mounts (gvfs)
    # and thumbnailing (tumbler). Nothing else pulls either in, and thunar in
    # home/common.nix is the consumer.
    services.gvfs.enable = true;
    services.tumbler.enable = true;

    environment.sessionVariables = {
      NIXOS_OZONE_WL = "1"; # Electron/Chromium on Wayland
      MOZ_ENABLE_WAYLAND = "1"; # Firefox on Wayland
    };

    environment.systemPackages = [ pkgs.wl-clipboard ];
  };
}
