# Flatpak: a second package manager, deliberately scoped.
#
# It is for the GUI apps nixpkgs does not carry or carries badly, and for apps
# that have to keep themselves current faster than a rebuild. That is the only
# thing it is for — CLI tools, services and anything that can be a Nix package
# or a flake input stay there. Every entry in `packages` is an explicit
# exception to "the tree is the truth"; the README lists the trade-offs.
#
# Only hosts with a display import this: `services.flatpak` asserts
# `xdg.portal.enable`, which modules/system/session provides and `server`
# does not.
{ self, inputs, ... }:
let
  profiles = {
    base = import ./_profiles/base.nix;
    comms = import ./_profiles/comms.nix;
    media = import ./_profiles/media.nix;
  };
in
{
  perSystem =
    { pkgs, ... }:
    {
      packages.sunflake-flatpak = import ./_cli.nix { inherit pkgs; };
    };

  flake.nixosModules.flatpak =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.sunflake.flatpak;

      selectedProfiles = map (name: profiles.${name}) cfg.profiles;

      # Collect appIds that have an explicit `commit` pin in Nix so the weekly
      # auto-update timer can temporarily mask them and avoid clobbering pins.
      pinnedApps = builtins.filter (x: x != null) (
        map (
          p: if builtins.isAttrs p && (p.commit or null) != null then p.appId else null
        ) config.services.flatpak.packages
      );

      autoupdateScript = pkgs.writeShellApplication {
        name = "flatpak-autoupdate";
        runtimeInputs = [
          pkgs.flatpak
          pkgs.gnugrep
        ];
        text = ''
          pinned=( ${lib.escapeShellArgs pinnedApps} )
          temp_masked=()

          cleanup() {
            for app in "''${temp_masked[@]}"; do
              flatpak mask --system --remove "$app" || true
            done
          }
          trap cleanup EXIT

          if [ "''${#pinned[@]}" -gt 0 ]; then
            existing_masks="$(flatpak mask --system 2>/dev/null || true)"
            for app in "''${pinned[@]}"; do
              if ! printf '%s\n' "$existing_masks" | grep -Fxq "$app"; then
                flatpak mask --system "$app"
                temp_masked+=("$app")
              fi
            done
          fi

          flatpak update --system --noninteractive -y
          flatpak uninstall --system --unused --noninteractive -y
        '';
      };

      globalOverrides = {
        global = {
          Context = {
            sockets =
              if cfg.waylandOnly then
                [
                  "wayland"
                  "!x11"
                  "!fallback-x11"
                ]
              else
                [
                  "wayland"
                  "x11"
                ];
          }
          // lib.optionalAttrs cfg.gtkThemeSync {
            filesystems = [
              "xdg-config/gtk-3.0:ro"
              "xdg-config/gtk-4.0:ro"
            ];
          };
          Environment = {
            XCURSOR_THEME = cfg.cursorTheme;
            XCURSOR_SIZE = cfg.cursorSize;
            XCURSOR_PATH = "/run/host/user-share/icons:/run/host/share/icons";
            # Prefer Wayland when the socket is present, and fall back cleanly
            # for apps granted `x11` or `fallback-x11`.
            ELECTRON_OZONE_PLATFORM_HINT = "auto";
          };
        };
      };
    in
    {
      key = "sunflake:flatpak";

      # nix-flatpak supplies `packages` / `remotes` / `overrides` and the
      # activation service that installs them. `enable` and `package` are nixpkgs'
      # own services.flatpak module, which is where the sandbox (bubblewrap,
      # fuse), polkit, the exports dirs on XDG_DATA_DIRS and the portal assertion
      # come from; both modules are needed.
      imports = [ inputs.nix-flatpak.nixosModules.nix-flatpak ];

      options.sunflake.flatpak = {
        profiles = lib.mkOption {
          type = lib.types.listOf (lib.types.enum (builtins.attrNames profiles));
          default = [
            "base"
            "comms"
            "media"
          ];
          description = "Flatpak app profiles to include in the declared system floor.";
        };

        extraPackages = lib.mkOption {
          type = lib.types.listOf (lib.types.either lib.types.str (lib.types.attrsOf lib.types.anything));
          default = [ ];
          description = "Additional Flatpak packages (strings or nix-flatpak attrsets) for this host.";
        };

        extraOverrides = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = { };
          description = "Additional per-app or global Flatpak overrides merged into services.flatpak.overrides.settings.";
        };

        waylandOnly = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Deny X11/fallback-x11 sockets globally unless a per-app override re-enables them.";
        };

        gtkThemeSync = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Bind xdg-config/gtk-{3,4}.0:ro globally so Caelestia's runtime gtk.css reaches GTK Flatpaks.";
        };

        cursorTheme = lib.mkOption {
          type = lib.types.str;
          default = "BreezeX-RosePine-Linux";
          description = "XCURSOR_THEME exported to Flatpak sandboxes.";
        };

        cursorSize = lib.mkOption {
          type = lib.types.str;
          default = "24";
          description = "XCURSOR_SIZE exported to Flatpak sandboxes.";
        };
      };

      config = {
        services.flatpak = {
          enable = true;

          packages = lib.concatLists (map (p: p.packages) selectedProfiles) ++ cfg.extraPackages;

          # A rebuild installs what is missing, but never upgrades. Upgrading at
          # activation would make `nixos-rebuild switch` network-dependent and
          # non-idempotent; the weekly timer below does the upgrading instead.
          update.onActivation = false;

          # Runtimes under /var/lib/flatpak are outside the Nix store, so no Nix
          # GC ever reclaims them. This drops the ones no installed app needs.
          uninstallUnused = true;

          overrides.settings = lib.mkMerge (
            [ globalOverrides ] ++ (map (p: p.overrides) selectedProfiles) ++ [ cfg.extraOverrides ]
          );
        };

        # Cursor and icon themes, system-side: that is the copy the sandbox can
        # see under /run/host/share/icons. Home Manager's copy still serves the
        # compositor and native apps; these exist for Flatpak.
        environment.systemPackages = with pkgs; [
          self.packages.${pkgs.stdenv.hostPlatform.system}.sunflake-flatpak
          rose-pine-cursor
          papirus-icon-theme
        ];

        # Declared-state manifest for `sunflake-flatpak status` (instant,
        # offline diffing against live system/user Flatpaks and overrides).
        environment.etc."sunflake/flatpak-declared.json".text = builtins.toJSON {
          packages = config.services.flatpak.packages;
          overrides = config.services.flatpak.overrides.settings;
        };

        # Allow active local wheel users to install, update and uninstall signed
        # system Flatpaks via Bazaar/Warehouse without a password prompt, matching
        # standard desktop expectations while keeping repo/remote changes admin-gated.
        security.polkit.extraConfig = ''
          polkit.addRule(function(action, subject) {
            if (
              subject.local &&
              subject.active &&
              subject.isInGroup("wheel") &&
              (
                action.id == "org.freedesktop.Flatpak.app-install" ||
                action.id == "org.freedesktop.Flatpak.runtime-install" ||
                action.id == "org.freedesktop.Flatpak.app-update" ||
                action.id == "org.freedesktop.Flatpak.runtime-update" ||
                action.id == "org.freedesktop.Flatpak.app-uninstall" ||
                action.id == "org.freedesktop.Flatpak.runtime-uninstall" ||
                action.id == "org.freedesktop.Flatpak.appstream-update" ||
                action.id == "org.freedesktop.Flatpak.metadata-update"
              )
            ) {
              return polkit.Result.YES;
            }
          });
        '';

        # Weekly auto-update for everything in the system installation (declared
        # or hand-installed), while temporarily masking Nix-pinned commits so
        # `flatpak update` never moves a pinned app off its declared commit.
        systemd.services.flatpak-autoupdate = {
          description = "Update installed Flatpak applications";
          serviceConfig = {
            Type = "oneshot";
            TimeoutStartSec = "1h";
            ExecStart = lib.getExe autoupdateScript;
          };
        };

        systemd.timers.flatpak-autoupdate = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "weekly";
            # A window missed while the laptop was asleep fires after resume.
            Persistent = true;
            # Not at exactly midnight on every machine.
            RandomizedDelaySec = "1h";
          };
        };
      };
    };
}
