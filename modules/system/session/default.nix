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
      config.common = {
        default = [ "gtk" ];
        # Route the Secret portal interface to gnome-keyring (enabled below);
        # with `default = [ "gtk" ]` alone, sandboxed apps asking for
        # org.freedesktop.impl.portal.Secret never reach the keyring.
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
      };
    };

    programs.dconf.enable = true; # GTK apps forget their settings without it
    services.gnome.gnome-keyring.enable = true; # secret service (browsers, git)
    services.udisks2.enable = true; # removable media as a normal user

    # What makes a GTK file manager functional: trash and remote mounts (gvfs)
    # and thumbnailing (tumbler). Nothing else pulls either in, and thunar in
    # home/desktop.nix is the consumer.
    services.gvfs.enable = true;
    services.tumbler.enable = true;

    # Keep the desktop timezone current via GeoClue2 and systemd-timedated so
    # the bar clock and hyprsunset's local-time schedule track the machine's
    # location. Requires `time.timeZone` to remain at `mkDefault` (or unset) on
    # hosts that import this module; `server` does not import `session` and
    # stays on fixed UTC.
    services.automatic-timezoned.enable = true;

    environment.sessionVariables = {
      NIXOS_OZONE_WL = "1"; # Electron/Chromium on Wayland
      MOZ_ENABLE_WAYLAND = "1"; # Firefox on Wayland
    };

    environment.systemPackages = [ pkgs.wl-clipboard ];
  };
}
