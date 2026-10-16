# The system side of a graphical session: everything a Wayland compositor
# expects to find already running, that is not the compositor itself.
{ ... }: {
  flake.nixosModules.session = { pkgs, ... }: {
    key = "sunflake:session";

    # Portals are how desktop applications ask the session to do privileged
    # things: file pickers, screenshots, screen sharing. Without
    # xdg-desktop-portal, opening a file dialog in a GTK app simply hangs.
    xdg.portal = {
      enable = true;
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];

      # Since xdg-desktop-portal 1.17 the backend is no longer chosen by
      # filename order — without an explicit config the portals simply do not
      # work, and nixpkgs raises an evaluation warning about it. `common` is
      # the fallback for any desktop; a compositor module adds its own
      # per-desktop entry on top (the Hyprland module sets
      # `xdg.portal.config.hyprland`), which is where the compositor's portal
      # belongs rather than here.
      config.common.default = [ "gtk" ];
    };

    # GTK applications persist their settings through dconf. Without the daemon
    # every preference is forgotten when the app exits.
    programs.dconf.enable = true;

    # Secret service, so applications that want to store a password have
    # somewhere to put it (browsers, git, NetworkManager profiles). This
    # module also wires itself into the `login` PAM service, which is the one
    # a console login uses.
    services.gnome.gnome-keyring.enable = true;

    # Removable media: mounting a USB stick as a normal user.
    services.udisks2.enable = true;

    # Wayland for the applications that need to be told. mkDefault so a host
    # can override — some Electron builds want a different value, and a future
    # home-manager config may set its own.
    environment.sessionVariables = {
      NIXOS_OZONE_WL = "1"; # Electron/Chromium: use the Wayland backend
      MOZ_ENABLE_WAYLAND = "1"; # Firefox: the same
    };

    # Clipboard access from the terminal. The compositor provides the
    # clipboard; this is the client side of it.
    environment.systemPackages = [ pkgs.wl-clipboard ];

    # Not here, deliberately:
    #   services.gvfs    — trash/network locations in GTK file choosers
    #   services.avahi   — mDNS discovery (printers, casting)
    #   services.printing — CUPS; add when there is a printer
    # All three are app-layer conveniences rather than session prerequisites.
  };
}
