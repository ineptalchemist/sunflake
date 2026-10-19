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

    # Desktop utilities. User-level on purpose: a system package would put them
    # on every account, and none of these is a service. The one that looks like
    # one, blueman, is deliberately only the manager — enabling
    # `services.blueman` would add a second bluetooth indicator next to the
    # shell's own widget, the same reason networkmanagerapplet stays out.
    pavucontrol # volume mixer; pamixer is the CLI half (system/audio)
    blueman # bluetooth manager
    playerctl # MPRIS control
    imv # images
    mpv # video
    thunar # file manager; its CSS template ships with the CLI (enableGtk)
    zathura # PDFs
    wf-recorder # screen recording
    satty # screenshot annotation

    # The GTK theme the generated gtk.css pairs with: `apply_gtk`
    # dconf-writes `gtk-theme='adw-gtk3-dark'`, and without this package that
    # name resolves to nothing.
    adw-gtk3
  ];

  # btop follows the scheme through the CLI's `enableBtop`, which writes
  # ~/.config/btop/themes/caelestia.theme on every scheme change. The theme
  # file alone does nothing — btop reads a theme *name* from btop.conf, and
  # Home Manager is the only writer of that file.
  #
  # `save_config_on_exit` is off because that file is a symlink into the store:
  # btop's default is to write its settings back on exit, which would fail.
  programs.btop = {
    enable = true;
    settings = {
      color_theme = "caelestia";
      save_config_on_exit = false;
    };
  };

  systemd.user.sessionVariables = {
    QT_QPA_PLATFORMTHEME = "qtengine";
    QT_PLUGIN_PATH = "${pkgs.qtengine}/lib/qt-6/plugins:${pkgs.darkly}/lib/qt-6/plugins";

    # gvfs's GIO module registers the `trash`, `computer` and `sftp` schemes,
    # and Thunar's Preferences page insists on all three: without them it says
    # "It looks like gvfs is not available" and trash, removable media and
    # remote browsing stop working. services.gvfs puts this in the PAM
    # environment, but Thunar's own wrapper only *prefixes* GIO_EXTRA_MODULES
    # with dconf and xfconf — a GUI process that did not inherit the value is
    # left with no gvfs at all. environment.d is the copy a GUI is guaranteed
    # to read. `gnome.gvfs` because that is the build services.gvfs enables.
    GIO_EXTRA_MODULES = "${pkgs.gnome.gvfs}/lib/gio/modules:${pkgs.dconf.lib}/lib/gio/modules";
  };
}
