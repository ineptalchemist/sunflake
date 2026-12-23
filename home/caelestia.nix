# Caelestia, the desktop shell (Quickshell/QML), run inside the Hyprland
# session. Its module comes from upstream's flake, not nixpkgs — see flake.nix.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
{
  programs.caelestia = {
    enable = true;

    # Without this `caelestia` is absent from the user's PATH, and every
    # screenshot/clipboard/emoji keybind fails with "command not found": the
    # package only puts the CLI on the shell's own wrapped PATH.
    cli.enable = true;

    # What the CLI's theming engine does on every scheme change — and, because
    # `check()` in the CLI's theme.py reads `cfg[key] if key in cfg else True`,
    # what it must be told *not* to do. Every toggle defaults to true, so an
    # omitted key is an enabled key: the `false` entries below are load-bearing.
    #
    # On: the two the shell needs (Hyprland's window colours, the terminal
    # palette), the toolkits (GTK/Qt), and the tools installed here that have a
    # generated theme (btop, fuzzel). The terminal palette only reaches a
    # *new* terminal because home/shell.nix re-emits sequences.txt at fish startup.
    #
    # Off: every application that is not installed — Discord, Spicetify,
    # Pandora, Warp, Chromium, htop (deliberately out), nvtop and cava.
    # Zed is full-profile only (home/editor.nix + home/full.nix), so the base
    # desktop keeps enableZed off; home/full.nix turns it on.
    cli.settings.theme = {
      enableTerm = true;
      enableHypr = true;
      enableGtk = true;
      enableQt = true;
      enableBtop = true;
      enableFuzzel = true;

      # The theme file Zed reads, written to
      # ~/.config/zed/themes/caelestia.json on every scheme change.
      enableZed = lib.mkDefault false;

      enableDiscord = false;
      enableSpicetify = false;
      enablePandora = false;
      enableWarp = false;
      enableChromium = false;
      enableHtop = false;
      enableNvtop = false;
      enableCava = false;

      # The CLI's fuzzel template hardcodes `terminal=foot -e`, and foot is not
      # installed here (home/hyprland.nix binds ghostty). The template is
      # written before this hook runs, so patch the line rather than lose the
      # scheme colours the rest of the template carries.
      postHook = "sed -i 's|^terminal=foot -e$|terminal=ghostty -e|' ~/.config/fuzzel/fuzzel.ini";
    };

    # Upstream's `with-cli` package — the same derivation the module would use
    # by default — with patches/caelestia-wallpaper-list.patch on top. The
    # launcher's wallpaper drawer collapses an even number of cards to an odd
    # one, so a folder with exactly two wallpapers only ever showed one: the
    # second was laid out off the view. The patch shows the pair and widens the
    # centred PathView's highlight range to match.
    #
    # QML only: the shell derivation installs the QML tree, so neither the
    # plugin nor the quickshell build is touched. The patch is pinned to the
    # caelestia flake rev and has to be re-applied by hand after
    # `nix flake update` — patches/README.md has the recipe, and a stale patch
    # fails loudly at patchPhase rather than being skipped.
    package =
      inputs.caelestia.packages.${pkgs.stdenv.hostPlatform.system}.with-cli.overrideAttrs
        (old: {
          patches = (old.patches or [ ]) ++ [ ../patches/caelestia-wallpaper-list.patch ];
        });

    # `systemd.enable` left on, targeting graphical-session.target.
    #
    # Two things not to do: set `settings`/`extraConfig` *and* use the shell's
    # settings GUI (both write shell.json), or add the wiki's
    # `hl.on("hyprland.start", exec_cmd("caelestia shell -d"))` — with the
    # service on that starts a second shell.

    settings = {
      # `base` and `layers` are left at their defaults (0.85 and 0.4): they are
      # tuned through the shell's own appearance controls, and `enabled` is the
      # only thing that was flipped here.
      appearance.transparency.enabled = true;
      appearance.transparency.base = 0.75;
      appearance.anim.durations.scale = 1.25;
      appearance.deformScale = 0.5;

      # The corner radius of the shell's own elements — panels, cards, buttons.
      # A multiplier, not a pixel value: it scales a ladder of tokens
      # (4, 8, 12, 16, 20, 28, 32, 48). This panel runs at scale 1.6, so a token
      # lands on whole device pixels only when the multiplier is a multiple of
      # 1/6.4 (= 1 / (scale × 4), the 4 being the ladder's step): 0.46875 is
      # 3/6.4, which puts the steps at 3, 6, 9, 12, 15, 21, 24 and 36 device
      # pixels. 0.4 — what this used to be — put them at 2.56 and up, every one
      # of them between pixels; 0.3125 (2/6.4) is the other exact choice, and
      # squarer: 2, 4, 6, 8, 10, 14, 16, 24. Independent of `border.rounding`
      # below: the two go opposite ways here — the shell's own elements
      # squarer, the window's curve rounder.
      #
      # One step of this ladder is unreachable: `full` is INT_MAX (what "pill
      # shaped" means) and `AppearanceRounding::full()` returns it unscaled, so
      # fully-rounded things — the status icons container among them — stay
      # perfectly round at any scale. That is the one thing `scale` cannot
      # sharpen.
      appearance.rounding.scale = 0.46875;

      # An auto-hiding bar, shown while the pointer is over it (`showOnHover`
      # defaults true). Reveals at `dragThreshold` pixels of movement.
      bar.persistent = false;

      # The corner radius of the screen-edge border, in pixels —
      # upstream's 25 is a pronounced curve. Drawn by the `drawers` layer as a
      # blob-inverted rect, and animated to zero while a window is fullscreen,
      # so this is the screen-edge radius, not a panel's.
      #
      # This is NOT `appearance.rounding.scale`, which rounds the shell's own
      # panels and cards instead — a separate axis, set above.
      #
      # It is kept equal to Hyprland's `windowRounding` (home/hypr-vars.lua) so
      # the frame and the windows carry one curve; change one, change the other.
      # 10 is the value that is exact on this panel's 1.6 scale — 16 device
      # pixels where 8 was 12.8; home/hypr-vars.lua carries that arithmetic.
      #
      # `thickness` is the border's width in px. It is not paint-only:
      # `drawers/Regions.qml` insets the drawer's layer-shell input mask by
      # `clampedThickness` on every side, so each step up also shrinks the
      # drawer's clickable area by that much. There is a floor of 2px
      # (`BorderConfig::minThickness`), which is why a 0 here clamps rather than
      # removing the border.
      #
      # The band is drawn inward from the *screen edge* (`drawers/Exclusions.qml`
      # reserves it as an exclusive zone), not hugging the window, so its
      # visible width is capped by `gaps_workspaces` (20, in
      # home/hypr/variables.lua) — raise this past that and the band slides
      # under the window rather than getting bolder.
      #
      # `smoothing` (20) is left alone: it is the blob blend that keeps the
      # border meeting the bar and the drawers cleanly, which is still doing
      # work at a small radius.
      border.rounding = 10;

      # Without this the shell opens its default `foot`, which is not installed
      # here — home/hyprland.nix binds ghostty as the terminal.
      #
      # `-e` is load-bearing, and its absence fails only at runtime. The shell
      # does not run a `Terminal=true` entry's command itself; it builds
      #   [...terminal, <shellDir>/assets/wrap_term_launch.sh, ...entry.command]
      # and hands that to the terminal. foot, the upstream default, takes a
      # command positionally; ghostty does not. Every argument that is not
      # `--key=value`, `+action` or `-e <cmd>` is read as a command-line
      # *config field* and reported as a diagnostic — so plain `["ghostty"]`
      # turns the launch into `ghostty <script> yazi`, which answers
      #   cli:1:<script>: invalid field
      #   cli:2:yazi: invalid field
      # and opens no window. This is also the calculator entry's path, which
      # appends `fish -C …` the same way.
      general.apps = {
        terminal = [
          "ghostty"
          "-e"
        ];

        # Caelestia's default audio app; this tree installs it in
        # home/desktop.nix, and the dots' table names it too.
        audio = [ "pwvucontrol" ];

        # The shell's media widget reads MPRIS; mpv is what this tree installs.
        playback = [ "mpv" ];

        explorer = [ "thunar" ];
      };

      # Idle policy. Caelestia's default ends with `suspendThenHibernate`;
      # its SessionManager already falls back to `suspend` when hibernation is
      # unavailable, but this tree has no swap and sets AllowHibernation = "no",
      # so name the action directly instead of taking the fallback path.
      general.idle = {
        lockBeforeSleep = true;
        inhibitWhenAudio = true;
        timeouts = [
          {
            timeout = 900;
            idleAction = "lock";
          }
          {
            # Lock before blanking: DPMS at five minutes would leave the
            # session unlocked behind a dark screen for ten minutes.
            timeout = 1200;
            idleAction = "dpms off";
            returnAction = "dpms on";
          }
          {
            # Thirty minutes, not ten: `lockBeforeSleep` locks before a
            # suspend, so a shorter suspend would make the 15-minute lock
            # timeout unreachable.
            timeout = 1800;
            idleAction = "suspend";

            # Keep the session alive while charging. The lock and DPMS
            # timeouts above still run, so a closed lid on AC locks and blanks
            # the screen without suspending a build or sync.
            inhibitWhenCharging = true;
          }
        ];
      };

      # Logout must not use the shell's default `Session.Terminate()` path.
      # Under UWSM + SDDM that makes logind SIGTERM every process in the
      # session scope at once — Hyprland and sddm-helper included — so
      # Hyprland aborts (SIGABRT) and SDDM logs "Process crashed" instead of
      # restarting the greeter, leaving a blank VT until a power cycle.
      # `uwsm stop` is UWSM's own ordered shutdown and returns cleanly to the
      # greeter. A command the SessionManager does not recognise falls through
      # to execDetached, which is what actually runs it (see upstream
      # modules/session/Content.qml). Shutdown/reboot/hibernate use a
      # different, working code path (login1.Manager.*) and stay default.
      #
      # `uwsm` is named by store path, not bare name: execDetached resolves it
      # against the shell service's own PATH, and that PATH is whatever the
      # user manager inherited from PAM — not something to rely on. The store
      # path is the same binary that manages the session, so the stop lands on
      # the right uwsm regardless.
      session.commands.logout = [
        "${pkgs.uwsm}/bin/uwsm"
        "stop"
      ];

      # A Nix list REPLACES the shell's default list rather than merging into
      # it: the loader deletes every element and rebuilds from the array, and
      # elements parsed from JSON carry no fallback. So this has to name all
      # seven icons in the order they should appear — omit one and it is gone
      # from the bar entirely, not reset to its default.
      #
      # The seven valid ids are the `roleValue`s in the bar's StatusIcons.qml.
      # An id outside that set renders nothing, silently.
      #
      # audio and microphone ship disabled; microphone needs a PipeWire capture
      # source to show anything but a muted icon. kbLayout shows the active
      # layout as text, and no input layout is configured in home/hyprland.nix,
      # so it reads as the XKB default — drop it if that is noise to you.
      #
      # battery is kept on for both towers too: with no battery present the icon
      # falls back to the active power profile.
      bar.statusIcons = [
        {
          id = "lockStatus";
          enabled = true;
        }
        {
          id = "audio";
          enabled = true;
        }
        {
          id = "microphone";
          enabled = true;
        }
        {
          id = "kbLayout";
          enabled = true;
        }
        {
          id = "network";
          enabled = true;
        }
        {
          id = "bluetooth";
          enabled = true;
        }
        {
          id = "battery";
          enabled = true;
        }
      ];

      # Thunar ships its Preferences dialog as a desktop entry of its own
      # (`thunar-settings.desktop`), separate from `thunar.desktop`, so the
      # launcher lists "Thunar Preferences" as an app once it has been opened.
      # `hiddenApps` matches desktop-entry ids, not display names — an exact
      # match unless the entry is written as `^...$` — and hides the launcher
      # entry only; the dialog still opens from Thunar's own menu. The
      # Bluetooth Adapters window has its own entry too, and the manager is the
      # only part of blueman this tree installs on purpose.
      launcher.hiddenApps = [
        "thunar-settings"
        "blueman-adapters"
      ];
    };
  };

  # Home Manager will not overwrite a file it did not create: `checkLinkTargets`
  # aborts the whole activation with "would be clobbered". `force` is what makes
  # the ownership unambiguous here — this path belongs to Nix, and the shell's
  # own settings GUI writing to it is exactly what we decided against.
  #
  # The consequence is worth stating: the file becomes a symlink into the
  # read-only store, so a GUI save fails rather than persisting. That is the
  # declarative trade — edit `settings` above and switch, never open the GUI.
  #
  # Guarded by the same condition the module uses to generate the file: with
  # `settings` and `extraConfig` both empty it drops the entry, and a bare
  # `force` would then leave one with no source, which fails evaluation.
  xdg.configFile = lib.mkMerge [
    (lib.mkIf (config.programs.caelestia.settings != { } || config.programs.caelestia.extraConfig != "")
      {
        "caelestia/shell.json".force = true;
      }
    )
    {
      # Override the shell's expressive spatial curves (which default to
      # overshooting/bouncy beziers with y > 1.0 in `tokens.hpp`) with smooth
      # deceleration curves.
      "caelestia/shell-tokens.json" = {
        force = true;
        text = builtins.toJSON {
          appearance.curves = {
            expressiveFastSpatial = [
              0.28
              0.9
              0.36
              1
              1
              1
            ];
            expressiveDefaultSpatial = [
              0.28
              0.9
              0.36
              1
              1
              1
            ];
            expressiveSlowSpatial = [
              0.28
              0.9
              0.36
              1
              1
              1
            ];
          };
        };
      };
    }
  ];

  # `org.quickshell.desktop` lives inside Caelestia's private `quickshell-wrapped`
  # dependency rather than the top-level shell derivation, so it never lands in
  # the user profile's `share/applications` and `xdg-desktop-portal` logs
  # `App info not found for 'org.quickshell'` on every login. Shipping the
  # upstream 5-line entry here puts it on `$XDG_DATA_DIRS` without exposing
  # `qs` on the user's PATH.
  xdg.dataFile."applications/org.quickshell.desktop".text = ''
    [Desktop Entry]
    Version=1.5
    Type=Application
    NoDisplay=true

    Name=Quickshell
    Icon=org.quickshell
  '';

  # Upstream's module adds X-Restart-Triggers the moment `settings` is non-empty,
  # so every `home-manager switch` restarted the shell inside the activation
  # window. That is a bad time to restart it: the outgoing instance still holds
  # the session lock until it has actually exited (TimeoutStopSec is 5s), and a
  # new instance reaching for a lock the old one has not released leaves the
  # screen stuck behind a lock screen with no shell behind it. On 2026-10-18
  # that needed a forced power off to recover.
  #
  # Nothing is lost by dropping it. SettingsFile watches shell.json with a
  # QFileSystemWatcher and reloads on change — 50ms debounce, retries for a
  # half-written file, and explicit handling for the file being replaced, which
  # is what activation does to it. The shell applies configuration live; it
  # never needed the restart.
  #
  # To pick up a config change after a switch, restart the shell deliberately:
  # SUPER + CTRL + SHIFT + R, or log out and back in.
  systemd.user.services.caelestia.Unit.X-Restart-Triggers = lib.mkForce [ ];

  # Upstream's unit says `Restart=on-failure`, which does not cover a *clean*
  # exit — and a clean exit is what a second shell invocation produces when it
  # asks the running instance to quit over IPC ("Exiting due to IPC request",
  # status 0). The unit then stays dead, the shell is gone, and with it the
  # lock: SUPER+L does nothing because nothing registers `caelestia:lock`.
  #
  # `always` makes this unit the shell's single, self-healing owner. A side
  # benefit is the record: systemd journals the exit status or signal of every
  # attempt, which `on-failure` never wrote for the clean exits above. It does
  # not make a stray `caelestia shell` safe — keep the unit the only launcher.
  systemd.user.services.caelestia.Service.Restart = lib.mkForce "always";
}
