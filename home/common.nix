# Shared home config for every graphical host. A plain home-manager module, only
# referenced from modules/home-manager.nix.
{ pkgs, ... }: {
  # `home.username` / `home.homeDirectory` are set per host (home/<host>.nix) —
  # the account differs between machines, so it does not belong here.

  # Pins which home-manager defaults apply — do not change it later.
  home.stateVersion = "26.05";

  # A polkit *agent*: the daemon alone never puts a privilege prompt on screen,
  # and nixpkgs ships no module for one, so this mirrors the unit the package
  # provides.
  systemd.user.services.hyprpolkitagent = {
    Unit = {
      Description = "Polkit authentication agent";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent";
      Slice = "session.slice";
      TimeoutStopSec = "5sec";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  services.cliphist.enable = true; # clipboard history; wl-clipboard is system-side

  # Qt applications follow the shell's colour scheme through qtengine — the
  # platform theme the caelestia CLI rewrites ~/.config/qtengine/ for on every
  # scheme change. Three things make that work here:
  #
  #   * `qtengine` provides the plugin; it is in no Qt app's closure, so it has
  #     to be named explicitly on QT_PLUGIN_PATH. A *session* variable is the
  #     right place: nixpkgs' Qt wrappers append to an inherited
  #     QT_PLUGIN_PATH rather than replacing it, so every app picks it up.
  #   * `darkly` is the widget style the CLI's generated config names, and
  #     Papirus the icon theme.
  #   * `papirus-folders` is deliberately absent: it recolours the icon theme in
  #     place, which the read-only store forbids, and the CLI skips it when the
  #     theme is not under one of the paths it looks at.
  #
  # `systemd.user.sessionVariables` (not `home.sessionVariables`) is what puts
  # these in `environment.d`, which the user manager — and so the whole session
  # — reads at login. GUI apps do not read shell profiles.
  home.packages = with pkgs; [
    qtengine
    darkly
    papirus-icon-theme

    # The pointer theme, named by XCURSOR_THEME in home/hypr/hyprland/env.lua.
    # `home.packages` rather than `home.pointerCursor`: the module would set
    # XCURSOR_THEME and XCURSOR_SIZE itself, and env.lua already sets both, so
    # two writers on one session variable is a race nobody needs to debug.
    #
    # `home.packages` puts it under the profile's share/icons, which is on
    # XDG_DATA_DIRS, and Xcursor searches there — same path papirus takes.
    rose-pine-cursor
  ];

  systemd.user.sessionVariables = {
    QT_QPA_PLATFORMTHEME = "qtengine";
    QT_PLUGIN_PATH = "${pkgs.qtengine}/lib/qt-6/plugins:${pkgs.darkly}/lib/qt-6/plugins";
  };
}
