# Shared home config for every graphical host. A plain home-manager module, only
# referenced from modules/home-manager.nix.
{
  inputs,
  pkgs,
  config,
  ...
}:
let
  # hermes-agent's flake never passes a release version into its Nix package,
  # so the install stamp reports baseVersion 0.0.0 and every plugin manifest's
  # `requires_hermes` gate rejects it. Override the stamp's version with the
  # latest upstream release; bump it when the flake input moves. The desktop
  # app is built from the same overridden package, so take it from this
  # attribute instead of the flake's separate `desktop` output.
  hermesVersion = "1.0.3";
  hermes = inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.default.override {
    version = hermesVersion;
  };
in
{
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

  # Package-only pin of the Albedo harness from the `albedo` flake input:
  # ~/.albedo config and the daemon launch stay as they are outside Nix.
  # services.albedo.enable is deliberately left off — that would adopt the
  # module's daemon service and settings management.
  programs.albedo.enable = true;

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
    # Wrapped, not plain `hermes`: the cognee memory plugin's private runtime
    # venv (~/.cognee-plugin) loads manylinux wheels (numpy, onnxruntime,
    # lancedb), and those dlopen libstdc++ from the *running process*, which
    # nix-ld does not cover. LD_LIBRARY_PATH is set only for this wrapper so
    # hermes and the cognee server it spawns can find the C/C++ runtime,
    # without leaking the variable into every other program in the session.
    (writeShellScriptBin "hermes" ''
      export LD_LIBRARY_PATH="${stdenv.cc.cc.lib}/lib''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
      exec ${hermes}/bin/hermes "$@"
    '')
    hermes.hermesDesktop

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
    pwvucontrol # volume mixer; pamixer is the CLI half (system/audio)
    blueman # bluetooth manager
    playerctl # MPRIS control
    loupe # images; imv's own desktop entries were all NoDisplay
    kdePackages.kamoso # webcam photos/video; Qt, so it follows the shell's scheme
    # mpv with the MPRIS script: Caelestia's Players service reads MPRIS, so
    # this is what puts mpv in the media widget and on the hardware media keys.
    (mpv.override { scripts = [ mpvScripts.mpris ]; })
    # File manager plus the archive plugin: right-click Extract Here and
    # Create Archive in Thunar. Its CSS template ships with the CLI
    # (enableGtk); `file-roller` below is the backend the plugin calls.
    (thunar.override {
      thunarPlugins = [ thunar-archive-plugin ];
    })
    file-roller # archives; the backend for Thunar's archive plugin
    gnome-disk-utility # disks: format, image write, SMART, benchmarks (udisks2/polkit)
    warehouse # Flatpak manager: installed apps, versions, data, remotes
    # Visual git clients. Both are free (MIT) and stay on plain git state, so
    # an agent can keep committing in the same checkout while they are open.
    gittyup # native Qt history browser, line staging
    github-desktop # GitHub's own Electron client
    mission-center # GUI system monitor; btop remains the CLI view
    # Backups. pika-backup is the GUI for borg repositories, usually an
    # external disk; restic is the scriptable CLI in modules/system/cli. A
    # scheduled restic timer needs a destination and a password in sops, so
    # that is deliberately not guessed here — docs/backup.md has the options.
    pika-backup
    libreoffice # native, so the GTK theme applies; PDFs stay with Zathura
    zathura # PDFs
    wf-recorder # manual fallback; `caelestia record` is the primary recorder
    xdg-utils # xdg-open/xdg-mime for the shell; the CLI carries its own copy

    # The GTK theme the generated gtk.css pairs with: `apply_gtk`
    # dconf-writes `gtk-theme='adw-gtk3-dark'`, and without this package that
    # name resolves to nothing.
    adw-gtk3
  ];

  # Default handlers for the apps above. `home/browser.nix` enables
  # `xdg.mimeApps` and fills the browser entries; this adds the rest. The
  # package list is read at build time, so the mappings track what each package
  # ships instead of a hand-copied MIME list; order is priority (loupe before
  # any later image handler).
  #
  # Zathura is deliberately *not* in that list: its comic plugin advertises
  # `application/zip`, `application/x-7z-compressed`, `application/x-rar`,
  # `application/x-tar` and even `inode/directory`, which would make a generic
  # archive or folder open in a comic reader. Its document types are named
  # explicitly instead, and those generic associations are removed.
  xdg.mimeApps = {
    enable = true;

    defaultApplicationPackages = with pkgs; [
      thunar
      loupe
      mpv
      file-roller
      warehouse
    ];

    defaultApplications = {
      # Zed (home/editor.nix). `text/plain` is the important one: the Zen
      # module claims it as a mkDefault, and this is what stops `xdg-open
      # README.md` from opening a browser. The remaining entries are the code
      # and data types Zed actually edits.
      "text/plain" = "dev.zed.Zed.desktop";
      "application/x-zerosize" = "dev.zed.Zed.desktop";
      "application/json" = "dev.zed.Zed.desktop";
      "application/toml" = "dev.zed.Zed.desktop";
      "application/yaml" = "dev.zed.Zed.desktop";
      "text/yaml" = "dev.zed.Zed.desktop";
      "text/markdown" = "dev.zed.Zed.desktop";
      "text/x-nix" = "dev.zed.Zed.desktop";
      "text/x-lua" = "dev.zed.Zed.desktop";

      # LibreOffice, native from home.packages below. These are the generic
      # desktop ids the nixpkgs package exports; writer/calc/impress are named
      # explicitly rather than putting LibreOffice in
      # `defaultApplicationPackages`, because Writer also advertises
      # `text/plain` (Zed owns that) and Draw advertises PDF (Zathura owns it).
      "application/msword" = "writer.desktop";
      "application/rtf" = "writer.desktop";
      "application/vnd.oasis.opendocument.text" = "writer.desktop";
      "application/vnd.openxmlformats-officedocument.wordprocessingml.document" = "writer.desktop";

      "application/vnd.ms-excel" = "calc.desktop";
      "text/csv" = "calc.desktop";
      "application/vnd.oasis.opendocument.spreadsheet" = "calc.desktop";
      "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" = "calc.desktop";

      "application/vnd.ms-powerpoint" = "impress.desktop";
      "application/vnd.oasis.opendocument.presentation" = "impress.desktop";
      "application/vnd.openxmlformats-officedocument.presentationml.presentation" = "impress.desktop";

      # Bazaar is a Flatpak now (modules/features/flatpak), but its exported
      # desktop entry still owns these schemes. Local `.flatpakref` files stay
      # with Warehouse through defaultApplicationPackages above.
      "x-scheme-handler/appstream" = "io.github.kolunmi.Bazaar.desktop";
      "x-scheme-handler/flatpak+https" = "io.github.kolunmi.Bazaar.desktop";

      "application/pdf" = "org.pwmt.zathura-pdf-mupdf.desktop";
      "application/epub+zip" = "org.pwmt.zathura-pdf-mupdf.desktop";
      "application/oxps" = "org.pwmt.zathura-pdf-mupdf.desktop";
      "application/x-fictionbook" = "org.pwmt.zathura-pdf-mupdf.desktop";
      "application/x-mobipocket-ebook" = "org.pwmt.zathura-pdf-mupdf.desktop";
      "application/x-cbr" = "org.pwmt.zathura-cb.desktop";
      "application/x-cbz" = "org.pwmt.zathura-cb.desktop";
      "application/x-cb7" = "org.pwmt.zathura-cb.desktop";
      "application/x-cbt" = "org.pwmt.zathura-cb.desktop";
      "image/vnd.djvu" = "org.pwmt.zathura-djvu.desktop";
      "application/postscript" = "org.pwmt.zathura-ps.desktop";
    };

    associations.removed = {
      "application/zip" = "org.pwmt.zathura-cb.desktop";
      "application/x-7z-compressed" = "org.pwmt.zathura-cb.desktop";
      "application/x-rar" = "org.pwmt.zathura-cb.desktop";
      "application/x-tar" = "org.pwmt.zathura-cb.desktop";
      "inode/directory" = "org.pwmt.zathura-cb.desktop";
    };
  };

  # The standard user directories. No Desktop (Caelestia draws no desktop
  # icons), no Public share and no Templates: nothing here reads them, and a
  # fresh home should not grow folders for their own sake. Pictures and Videos
  # are what the caelestia screenshot and recording paths use; Downloads is
  # what Zen uses.
  xdg.userDirs = {
    enable = true;
    createDirectories = true;
    desktop = null;
    publicShare = null;
    templates = null;
  };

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

  # A short path to the agents' workspace (the @agents tree under /agents), for
  # the human's convenience only: the sandboxes never see $HOME. A symlink, so
  # the tree stays where its permissions and bind maps expect it.
  home.file."agents".source = config.lib.file.mkOutOfStoreSymlink "/agents";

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

    # Point Hermes's `terminal.backend: docker` directly at Podman.
    HERMES_DOCKER_BINARY = "podman";
  };

  # The gateway unit is written by `hermes gateway install` with the raw
  # interpreter as ExecStart, so it never sees the `hermes` wrapper's
  # LD_LIBRARY_PATH. The cognee memory server it spawns loads numpy from
  # manylinux wheels, which need libstdc++ from the running process. A drop-in
  # rather than the unit itself: hermes regenerates the main unit, drop-ins
  # survive that.
  xdg.configFile."systemd/user/hermes-gateway.service.d/10-ld-library-path.conf".text = ''
    [Service]
    Environment="LD_LIBRARY_PATH=${pkgs.stdenv.cc.cc.lib}/lib"
    # The generated unit hardcodes the FHS PATH, so the gateway cannot see the
    # Nix profile: `docker` (podman's dockerCompat shim) and `hermes` itself are
    # invisible, and Hermes's docker terminal backend reports "Docker is not
    # installed". The user manager already carries the session PATH; restore it.
    Environment="PATH=%h/.nix-profile/bin:/nix/profile/bin:/etc/profiles/per-user/user/bin:/nix/var/nix/profiles/default/bin:/run/current-system/sw/bin:/run/wrappers/bin:/usr/local/bin:/usr/bin:/bin"
  '';

  # The system timer in modules/features/flatpak updates the system
  # installation. Bazaar and Warehouse can also install into the *user*
  # installation, which that timer never sees; this is the other half. It runs
  # as the user, so it needs no sudo and cannot touch the system installation.
  systemd.user.services.flatpak-autoupdate = {
    Unit.Description = "Update user-installed Flatpak applications";
    Service = {
      Type = "oneshot";
      TimeoutStartSec = "1h";
      ExecStart = [
        "${pkgs.flatpak}/bin/flatpak update --user --noninteractive -y"
        "${pkgs.flatpak}/bin/flatpak uninstall --user --unused --noninteractive -y"
      ];
    };
  };

  systemd.user.timers.flatpak-autoupdate = {
    Unit.Description = "Weekly update of user-installed Flatpak applications";
    Timer = {
      OnCalendar = "weekly";
      # A window missed while the laptop was asleep fires after resume.
      Persistent = true;
      # Not at exactly midnight on every machine.
      RandomizedDelaySec = "1h";
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
