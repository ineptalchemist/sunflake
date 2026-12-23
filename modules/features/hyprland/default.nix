# The compositor: Hyprland, system side. Its configuration is user-level and
# lives in home/hyprland.nix.
{ ... }: {
  flake.nixosModules.hyprland = { lib, ... }: {
    key = "sunflake:hyprland";

    programs.hyprland = {
      enable = true;

      # UWSM owns the session and is what brings up `graphical-session.target` —
      # the target the shell, the polkit agent and cliphist are bound to.
      # Nothing else starts it. Side effect: the uwsm module sets
      # `services.dbus.implementation = "broker"`.
      withUWSM = true;
    };

    # Explicitly select the UWSM-managed session entry in the display manager
    # (`DefaultSession=hyprland-uwsm.desktop` in sddm.conf) instead of relying
    # on `-` sorting before `.` when no state file exists yet.
    services.displayManager.defaultSession = lib.mkDefault "hyprland-uwsm";

    # An explicit `xdg.portal.config` entry beats a portal config *package*, and
    # modules/system/session sets `common.default = [ "gtk" ]`. Left at that,
    # ScreenCast would go to the GTK portal, which does not implement it.
    xdg.portal.config.hyprland.default = [
      "hyprland"
      "gtk"
    ];

    # The polkit agent is a user-session service and lives in home/desktop.nix.
  };
}
