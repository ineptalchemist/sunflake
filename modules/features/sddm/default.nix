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
      # same family as the Rosé Pine cursor (home/desktop.nix), so greeter,
      # cursor and windows read as one desktop.
      astro =
        (pkgs.sddm-astronaut.override {
          embeddedTheme = "astronaut";
          themeConfig = {
            Background = "Backgrounds/ismail-inceoglu-the-great-escape.jpeg";
            Font = "Iosevka"; # monospace clock/date face (modules/system/fonts)
            RoundCorners = "10"; # the windows' radius in home/hypr-vars.lua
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

      # The cursor bug that survived every theme/path fix is in weston's
      # input code, not in SDDM. When a client binds `wl_pointer` after the
      # seat already has pointer focus, `seat_get_pointer()` synthesises an
      # enter with `pointer->focus_serial`, which is still 0 if the client
      # had no pointer resource when the focus was set. QtWayland records
      # that serial as `mEnterSerial` and `updateCursor()` returns early on
      # 0, so the greeter never calls `wl_pointer.set_cursor` at all.
      #
      # That is a real race here, not a theoretical one: the greeter maps
      # while the seat advertises only keyboard+touch, and the pointer
      # capability arrives ~5 s later. With the real greeter under
      # `WAYLAND_DEBUG=1`, the trace is `wl_pointer#32.enter(0, …)` followed
      # by motion only — no set_cursor. A monitor hotplug re-enters with a
      # real serial, which is why the upstream symptom is "cursor appears
      # after replugging a monitor" (sddm#2214).
      #
      # The patch gives the synthetic enter a real serial. The overlay is
      # scoped to `weston`; the only consumer is the SDDM compositor.
      nixpkgs.overlays = [
        (final: prev: {
          weston = prev.weston.overrideAttrs (old: {
            patches = (old.patches or [ ]) ++ [
              ../../../patches/weston-pointer-enter-serial.patch
            ];
          });
        })
      ];

      services.displayManager.sddm = {
        enable = true;

        # Runs the Qt6 greeter on Wayland. This build is sddm 0.21.0, which
        # ships `sddm-greeter-qt6`; the theme declares no QtVersion and is
        # written for Qt6, so the two match. Leaving this off would start a
        # second X server for the greeter and then hand the session to Wayland
        # — `services.xserver` stays false, so there is nothing else wanting X.
        wayland.enable = true;

        # The greeter's cursor. The compositor is NOT where it comes from:
        # weston's DRM backend never loads a cursor theme — it draws whatever
        # buffer the Qt6 greeter hands it over `wl_pointer.set_cursor`, and
        # weston's `[shell] cursor-theme` config is only read by its *nested
        # wayland* backend (frontend/main.c). So the cursor is the greeter's,
        # and two things have to reach the greeter's environment:
        #
        #   * the NAME and SIZE — SDDM reads `[Theme] CursorTheme/CursorSize`
        #     into XCURSOR_THEME/XCURSOR_SIZE for the greeter (Greeter.cpp),
        #     and nixpkgs only emits those keys for its `breeze` theme, so with
        #     sddm-astronaut the greeter would otherwise ask for "default".
        #   * the PATH — the Qt6 greeter loads that theme through
        #     libwayland-cursor (`wl_cursor_theme_load`), whose search path is
        #     XCURSOR_PATH then ~/.icons, $XDG_DATA_HOME/icons, /usr/share/icons
        #     and /usr/share/pixmaps — NOT XDG_DATA_DIRS. The theme ships under
        #     /run/current-system/sw/share/icons (pkgs.rose-pine-cursor below),
        #     which none of those cover, so XCURSOR_PATH must be set on the
        #     greeter.
        #
        # `General.GreeterEnvironment` is the comma-separated KEY=VALUE list SDDM
        # injects into the greeter process (helper/Backend.cpp) — the right lever
        # for XCURSOR_PATH. Putting XCURSOR_PATH on the compositor command, or a
        # cursor-theme in weston.ini, reaches a compositor that never reads it.
        settings = {
          General.GreeterEnvironment = "XCURSOR_PATH=/run/current-system/sw/share/icons";
          Theme.CursorTheme = "BreezeX-RosePine-Linux";
          Theme.CursorSize = 24;
        };

        # The env above is necessary but was not sufficient. The greeter did
        # load the theme and it does ship a 24x24 arrow, but it never sent
        # `set_cursor`, so weston had no cursor buffer to draw. The remaining
        # bug is the serial-0 enter described on the overlay above; the patch
        # is what makes the greeter's cursor reach the compositor at all.

        # A path to the theme *directory*, not a package name — nixpkgs has no
        # registry for this option, so the store path is spelled out and will
        # break loudly if the package moves its layout.
        theme = "${astro}/share/sddm/themes/sddm-astronaut-theme";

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

      # Own the system-level cursor package directly so XCURSOR_PATH above
      # resolves even on a host that does not import modules/features/flatpak.
      environment.systemPackages = [ pkgs.rose-pine-cursor ];

      # SDDM lists BOTH session entries this system installs, and they share a
      # DesktopNames value, so they appear as two entries under one desktop name:
      #
      #   hyprland.desktop       -> start-hyprland          (bare compositor)
      #   hyprland-uwsm.desktop  -> uwsm start -e -D ...   (UWSM-managed)
      #
      # Pick the **uwsm-managed** one. UWSM is what brings up
      # graphical-session.target, and the shell (home/caelestia.nix), the polkit
      # agent (home/desktop.nix) and cliphist are all bound to that target —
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
