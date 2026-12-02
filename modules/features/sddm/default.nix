# Display manager: SDDM, with a themed greeter.
#
# This replaces greetd + ReGreet (the previous `modules/features/greetd`, now
# removed). The swap is not optional: nixpkgs has one `services.displayManager.
# default`, and leaving greetd enabled keeps it the default while SDDM sits in
# the closure unused — no warning, no error. Enabling SDDM without removing
# greetd was tried and produced exactly that.
#
# The greeter is sddm-astronaut (Keyitdev), chosen over the previous
# catppuccin-sddm-corners for a more modern look. It is Qt6-native — its QML
# imports `QtQuick.Effects` and `QtMultimedia`, the current-generation modules,
# not the `Qt5Compat.GraphicalEffects` the catppuccin fork needed — and it is
# driven from a single `.conf`, so the colours and background are declared here
# rather than hand-picked in a store path.
{ ... }: {
  flake.nixosModules.sddm =
    { pkgs, config, ... }:
    let
      # The theme, customised to the system's palette. `themeConfig` becomes a
      # `theme.conf.user` that overlays the theme's own `astronaut.conf`, and
      # the `overrideAttrs` drops one of the committed wallpapers into the
      # theme's `Backgrounds/` so `Background` can point at it by relative path
      # (the config only resolves paths relative to the theme directory).
      #
      # Colours are Catppuccin Macchiato with rosewater as the accent — the
      # same family as the Rosé Pine cursor (home/common.nix), so greeter,
      # cursor and windows read as one desktop.
      astro =
        (pkgs.sddm-astronaut.override {
          embeddedTheme = "astronaut";
          themeConfig = {
            Background = "Backgrounds/ismail-inceoglu-the-great-escape.jpeg";
            Font = "Iosevka"; # monospace clock/date face (modules/system/fonts)
            RoundCorners = "8"; # the windows' radius in home/hypr-vars.lua
            PartialBlur = "true"; # translucent form over a blurred backdrop
            FormPosition = "center";

            TimeTextColor = "#f4dbd6"; # rosewater
            HeaderTextColor = "#cad3f5"; # text
            DateTextColor = "#b8c0e0"; # subtext1
            BackgroundColor = "#24273a"; # base
            FormBackgroundColor = "#1e2030"; # mantle (0.3 alpha under PartialBlur)
            LoginFieldBackgroundColor = "#363a4f"; # surface0
            PasswordFieldBackgroundColor = "#363a4f";
            LoginFieldTextColor = "#cad3f5";
            PasswordFieldTextColor = "#cad3f5";
            UserIconColor = "#cad3f5";
            PasswordIconColor = "#cad3f5";
            PlaceholderTextColor = "#a5adcb"; # subtext0
            LoginButtonTextColor = "#181926"; # crust, contrast on rosewater
            LoginButtonBackgroundColor = "#f4dbd6"; # rosewater
            SystemButtonsIconsColor = "#b8c0e0";
            SessionButtonTextColor = "#b8c0e0";
            VirtualKeyboardButtonTextColor = "#b8c0e0";
            DropdownTextColor = "#cad3f5";
            DropdownSelectedBackgroundColor = "#f4dbd6";
            DropdownBackgroundColor = "#1e2030";
            HighlightTextColor = "#181926";
            HighlightBackgroundColor = "#f4dbd6";
            HighlightBorderColor = "#f4dbd6";
            HoverUserIconColor = "#f4dbd6";
            HoverPasswordIconColor = "#f4dbd6";
            HoverSystemButtonsIconsColor = "#f4dbd6";
            HoverSessionButtonTextColor = "#f4dbd6";
            HoverVirtualKeyboardButtonTextColor = "#f4dbd6";
          };
        }).overrideAttrs
          (old: {
            installPhase = old.installPhase + ''
              chmod u+w $out/share/sddm/themes/sddm-astronaut-theme/Backgrounds/
              cp ${../../../wallpapers/ismail-inceoglu-the-great-escape.jpeg} \
                $out/share/sddm/themes/sddm-astronaut-theme/Backgrounds/ismail-inceoglu-the-great-escape.jpeg
            '';
          });
    in
    {
      key = "sunflake:sddm";

      services.displayManager.sddm = {
        enable = true;

        # Runs the Qt6 greeter on Wayland. This build is sddm 0.21.0, which
        # ships `sddm-greeter-qt6`; the theme declares no QtVersion and is
        # written for Qt6, so the two match. Leaving this off would start a
        # second X server for the greeter and then hand the session to Wayland
        # — `services.xserver` stays false, so there is nothing else wanting X.
        wayland.enable = true;

        # weston draws the greeter's cursor and does NOT read XCURSOR_THEME
        # (grepping the weston binary/libweston: XCURSOR_THEME appears only in
        # the demo clients and xwayland). weston takes the cursor from
        # `weston.ini [shell] cursor-theme/cursor-size`; nixpkgs generates a
        # weston.ini with only [keyboard] + [libinput], so weston falls back to
        # the "default" theme, which NixOS does not ship — so it draws *no*
        # cursor at all (invisible, not merely unthemed). Rebuild the weston.ini
        # with a [shell] section naming an installed theme, keeping nixpkgs'
        # [keyboard]/[libinput] verbatim. Cost: a future nixpkgs change to those
        # defaults will not be picked up here. The theme is located via
        # XDG_DATA_DIRS on the display-manager service below.
        wayland.compositorCommand =
          let
            westonIni = (pkgs.formats.ini { }).generate "weston.ini" {
              shell = {
                cursor-theme = "BreezeX-RosePine-Linux";
                cursor-size = 24;
              };
              libinput = {
                enable-tap = config.services.libinput.mouse.tapping;
                left-handed = config.services.libinput.mouse.leftHanded;
              };
              keyboard = {
                keymap_model = config.services.xserver.xkb.model;
                keymap_layout = config.services.xserver.xkb.layout;
                keymap_variant = config.services.xserver.xkb.variant;
                keymap_options = config.services.xserver.xkb.options;
              };
            };
          in
          "${pkgs.weston}/bin/weston --shell=kiosk -c ${westonIni}";

        # A path to the theme *directory*, not a package name — nixpkgs has no
        # registry for this option, so the store path is spelled out and will
        # break loudly if the package moves its layout.
        theme = "${astro}/share/sddm/themes/sddm-astronaut-theme";

        # SDDM turns these into XCURSOR_THEME/XCURSOR_SIZE for the greeter and
        # the weston process it spawns. weston ignores them for its drawn
        # cursor (the weston.ini `[shell]` above is what fixes that), but the
        # Qt greeter reads them, so its own pointers (text fields, buttons)
        # match. Kept for that consistency.
        settings.Theme = {
          CursorTheme = "BreezeX-RosePine-Linux";
          CursorSize = 24;
        };

        # The theme's QML imports three Qt modules, and this option is the only
        # path from a package to the greeter's `NIXPKGS_QT6_QML_IMPORT_PATH`.
        # The theme package lists them in `propagatedBuildInputs`, which SDDM
        # does not read — same trap as the old catppuccin theme, but three
        # modules now:
        #
        #   * QtMultimedia is imported unconditionally in Main.qml (the
        #     MediaPlayer/VideoOutput are declared even for a static PNG), so
        #     the greeter never renders without `qtmultimedia`.
        #   * QtQuick.VirtualKeyboard loads via a `Loader` at startup.
        #   * QtSvg serves the theme's SVG assets.
        #
        # If any of these is missing the theme silently falls back to SDDM's
        # embedded one with only a "module ... is not installed" line in the
        # journal. Verified with the same `qmllint`-against-the-greeter-path
        # check the previous theme needed; rendering itself (font, corner
        # radius) still needs a real login to prove.
        extraPackages = with pkgs.qt6; [
          qtsvg
          qtmultimedia
          qtvirtualkeyboard
        ];

        # The theme does NOT follow the shell's colour scheme, and cannot: the
        # greeter runs before any session exists, so the Caelestia CLI's
        # scheme rewriting has not happened yet. It is hand-picked, and will
        # drift if the scheme changes. Worth remembering before blaming the CLI.
      };

      # SDDM builds the greeter environment from scratch and copies only a
      # whitelist from its own environment — XDG_DATA_DIRS among them
      # (Greeter.cpp) — then hands that environment to the greeter *and the
      # weston compositor it spawns*. This unit otherwise has no
      # XDG_DATA_DIRS, so weston has no path to the system icons where
      # pkgs.rose-pine-cursor lands (environment.systemPackages in
      # modules/features/flatpak), and libwayland-cursor searches
      # `$XDG_DATA_DIRS/icons`. With the [Theme] CursorTheme/CursorSize above
      # this is what puts the cursor on the login screen.
      systemd.services.display-manager.environment.XDG_DATA_DIRS = "/run/current-system/sw/share";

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
