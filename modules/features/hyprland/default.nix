# The compositor: Hyprland, plus the session-level plumbing it needs that the
# graphical layer does not already provide.
#
# The compositor's *configuration* is user-level and lives in home/hyprland.nix.
# This module only makes the session possible on the system side.
{ ... }: {
  flake.nixosModules.hyprland = { ... }: {
    key = "sunflake:hyprland";

    programs.hyprland = {
      enable = true;

      # UWSM owns the session: it runs the compositor as a systemd user service
      # and brings up `graphical-session.target` — the target that the Caelestia
      # shell service, the polkit agent and cliphist are all bound to. Nothing
      # else starts that target, so without this the shell never appears.
      #
      # Side effect worth knowing: the uwsm module sets
      # `services.dbus.implementation = "broker"`, replacing the classic dbus
      # daemon. That is upstream's intent rather than an accident.
      withUWSM = true;

      # XWayland stays at its default (on): anything X11-only needs it, and the
      # compositor provides it rather than the system.
    };

    # `programs.hyprland` already does the portal wiring for us:
    #   xdg.portal.extraPortals  = [ pkgs.xdg-desktop-portal-hyprland ]
    #   xdg.portal.configPackages = [ pkgs.hyprland ]
    # so screen sharing works from enabling it. The GTK portal configured in
    # modules/system/session stays as `config.common.default`, the fallback for
    # anything the compositor's portal does not serve.

    # The polkit *agent* is deliberately not here: it is a user-session service,
    # so it lives in home/common.nix with the other session services.
  };
}
