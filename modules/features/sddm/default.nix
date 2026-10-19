# Display manager: SDDM, with a themed greeter.
#
# This replaces greetd + ReGreet (the previous `modules/features/greetd`, now
# removed). The swap is not optional: nixpkgs has one `services.displayManager.
# default`, and leaving greetd enabled keeps it the default while SDDM sits in
# the closure unused — no warning, no error. Enabling SDDM without removing
# greetd was tried and produced exactly that.
#
# SDDM over ReGreet because its greeter is Qt6/QML and themable from Nix as a
# store path. ReGreet's `programs.regreet.extraCss` would have been the cheaper
# change, but it is GTK and the styling would have fought the rest of the
# desktop rather than joined it.
{ ... }: {
  flake.nixosModules.sddm = { pkgs, ... }: {
    key = "sunflake:sddm";

    services.displayManager.sddm = {
      enable = true;

      # Runs the Qt6 greeter on Wayland. This build is sddm 0.21.0, which
      # ships `sddm-greeter-qt6`; the theme below declares `QtVersion=6`, so
      # the two match. Leaving this off would start a second X server for the
      # greeter and then hand the session to Wayland — `services.xserver` stays
      # false, so there is nothing else wanting X.
      wayland.enable = true;

      # Catppuccin Macchiato, rounded: the same family as the Rosé Pine cursor
      # (home/common.nix), and its rounded corners echo the window radius in
      # home/hypr-vars.lua, so greeter, cursor and windows read as one desktop.
      #
      # The value is a path to the theme *directory*, not a package name —
      # nixpkgs has no registry for this option, so the store path is spelled
      # out and will break loudly if the package moves its layout.
      theme = "${pkgs.catppuccin-sddm-corners}/share/sddm/themes/catppuccin-sddm-corners";

      # Without this the greeter never renders at all, and nothing says why. The
      # theme's three components import `Qt5Compat.GraphicalEffects`, and the
      # greeter's QML import path carries only what is named here — Qt
      # Declarative always, Qt Wayland because of `wayland.enable` above. So the
      # import fails and SDDM drops the theme for its embedded one, silently:
      #
      #   components/PowerPanel.qml:3:1: module "Qt5Compat.GraphicalEffects" is not installed
      #   Main.qml:45:9: Type LoginPanel unavailable
      #   Fallback to embedded theme
      #
      # The theme package itself lists `qt5compat` in `propagatedBuildInputs`,
      # which is not a thing SDDM reads: this option is the only path from a
      # package to the greeter's `NIXPKGS_QT6_QML_IMPORT_PATH`, and it writes
      # into both `sddm` and `sddm-greeter-qt6`.
      #
      # Verified before this line existed, and it is the kind of check that
      # survives a theme upgrade — `qmllint` against the greeter's QML path:
      #
      #   -I <qtdeclarative>/lib/qt-6/qml                     -> Failed to import Qt5Compat.GraphicalEffects
      #   -I <qtdeclarative>/lib/qt-6/qml -I <qt5compat>/…     -> clean
      #
      # What it does *not* prove is that the theme looks right. Import resolution
      # is not rendering; the font and the corner radius below still fall back,
      # and only a real login shows that.
      extraPackages = [ pkgs.qt6.qt5compat ];

      # The remaining two things this theme asks for that the system does not
      # have, both cosmetic and both left to fontconfig/SDDM to fall back on:
      #   * `Font="Liga SFMono Nerd Font"` — that font is no longer in nixpkgs
      #     (removed with the whole `liga-sfmono` family). The monospace face
      #     here is `nerd-fonts.jetbrains-mono`; only the date, the time and the
      #     field placeholders are set in it, so the substitution is quiet.
      #   * `CornerRadius="5"`, against the windows' 8. Close enough to read as
      #     the same design; raise it in the theme's own theme.conf if it nags.
      #
      # The theme does NOT follow the shell's colour scheme, and cannot: the
      # greeter runs before any session exists, so the Caelestia CLI's
      # scheme rewriting has not happened yet. It is hand-picked, and will
      # drift if the scheme changes. Worth remembering before blaming the CLI.
    };

    # SDDM lists BOTH session entries this system installs, and they share a
    # DesktopNames value, so they appear as two entries under one desktop name:
    #
    #   hyprland.desktop       -> start-hyprland          (bare compositor)
    #   hyprland-uwsm.desktop  -> uwsm start -e -D ...   (UWSM-managed)
    #
    # Pick the **uwsm-managed** one. UWSM is what brings up
    # graphical-session.target, and the shell (home/caelestia.nix), the polkit
    # agent (home/common.nix) and cliphist are all bound to that target —
    # modules/features/hyprland says outright that nothing else starts it.
    # Logging into the bare entry yields a working Hyprland with no bar, no
    # launcher and no polkit prompts, and nothing errors to say so.
    #
    # The two are told apart by name, and the names come from `Name`, not from
    # `DesktopNames` — SDDM's `Session::displayName()` reads the former, and the
    # latter is what it matches against `XDG_CURRENT_DESKTOP`. So the greeter
    # shows "Hyprland" and "Hyprland (uwsm-managed)", and the choice above is
    # actually offered rather than being two identical rows.
    #
    # Both files come from the *hyprland package*, not from nixpkgs. Its module
    # and the Hyprland wiki both say `withUWSM` generates `hyprland-uwsm.desktop`,
    # and in nixpkgs 26.05 it does not: the option only sets
    # `programs.uwsm.enable`, and `programs.uwsm.waylandCompositors` — the
    # suboption its desktop-entry generator reads — stays empty. Nothing in the
    # store is produced by that generator.
    #
    # Worth knowing before "fixing" it by populating `waylandCompositors`:
    # nixpkgs would then write a file at the same relative path the hyprland
    # package already occupies, and a profile symlink tree holds one.
    #
    # Carried over from the greetd module this replaces. Not worked around:
    # nixpkgs offers no option to drop the bare entry, so hiding it would mean
    # editing a file out of the system path at activation — a worse trade than
    # naming the entry here once.
  };
}
