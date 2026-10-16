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

    # Portals. `programs.hyprland` already adds the compositor's portal
    # implementation, and registers `pkgs.hyprland` as a config package — and
    # that package ships
    #   share/xdg-desktop-portal/hyprland-portals.conf: default=hyprland;gtk
    # which is the preference we want.
    #
    # Except an explicit `xdg.portal.config` entry beats a config package, and
    # modules/system/session sets `config.common.default = [ "gtk" ]` (written
    # before any compositor existed, to silence the portal 1.17 warning). Left
    # alone that *downgrades* the preference to gtk — and the GTK portal does
    # not implement ScreenCast, so screen sharing would be the casualty. So the
    # compositor's preference is stated explicitly: `common` stays the fallback
    # for everything else, `hyprland` wins inside a Hyprland session.
    xdg.portal.config.hyprland.default = [
      "hyprland"
      "gtk"
    ];

    # The polkit *agent* is deliberately not here: it is a user-session service,
    # so it lives in home/common.nix with the other session services.
  };
}
