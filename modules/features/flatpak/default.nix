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
{
  flake.nixosModules.flatpak = { pkgs, ... }: {
    key = "sunflake:flatpak";

    # nix-flatpak supplies `packages` / `remotes` / `overrides` and the
    # activation service that installs them. `enable` and `package` are nixpkgs'
    # own services.flatpak module, which is where the sandbox (bubblewrap,
    # fuse), polkit, the exports dirs on XDG_DATA_DIRS and the portal assertion
    # come from; both modules are needed.
    imports = [ inputs.nix-flatpak.nixosModules.nix-flatpak ];

    services.flatpak = {
      enable = true;

      # A floor, not the whole installation: an app earns a place here when
      # nixpkgs has no package for it, or when it must track upstream releases.
      # Apps installed by hand are left alone (`uninstallUnmanaged` defaults
      # false), so this can still be used as a package manager directly.
      #
      # The three Proton apps are the first entries because `nixos-26.05` does
      # not carry their releases: at the 2026-10-15 pin it had Pass 1.36.1
      # against 1.42.0, Mail 1.13.0 against 1.15.1 and VPN 4.15.3 against
      # 4.18.7. Mail and Pass are self-contained Electron apps; the VPN is a GTK
      # app whose only system-side need is NetworkManager, which
      # modules/features/proton supplies. That is what makes Flatpak's sandbox a
      # good fit.
      #
      # Bazaar is the fourth: nixpkgs carries 0.7.15 while Flathub is the
      # storefront's own update channel, and a store that goes stale is worse
      # than the small cost of one Flatpak. Warehouse stays a native package
      # (2.2.0 at the pin) and is the local manager.
      #
      # Flatseal is the permissions half of the story: it shows and edits each
      # app's filesystem, device and socket access. Warehouse manages versions
      # and data; Bazaar installs; Flatseal audits the sandbox. It is a Flatpak
      # itself, so it lives under the same global Wayland-only override as
      # everything else.
      #
      # The P1 daily apps are Signal, Element, Obsidian and TIDAL Hi-Fi.
      # Signal and Element are Electron apps whose Flatpak wrappers need X11;
      # Obsidian and TIDAL have Wayland wrappers but their manifests ask for a
      # fallback. The per-app overrides below keep them working without
      # weakening the global Wayland-only rule.
      #
      # TIDAL Hi-Fi is the unofficial MIT-licensed Electron wrapper
      # (com.mastermindzh.tidal-hifi): TIDAL ships no official Linux desktop
      # app, and Flathub is where the wrapper's Widevine support is packaged.
      # It is Flathub-verified, unlike the Proton entries.
      #
      # Caveat: the Proton entries are Flathub community builds, not
      # Flathub-verified, and the VPN listing says outright that it is not an
      # official Proton app. Flathub is their update channel — the weekly timer
      # below — not this repository.
      packages = [
        "me.proton.Mail"
        "me.proton.Pass"
        "com.protonvpn.www"
        "io.github.kolunmi.Bazaar"
        "com.github.tchx84.Flatseal"
        "org.signal.Signal"
        "im.riot.Riot"
        "md.obsidian.Obsidian"
        "com.mastermindzh.tidal-hifi"
        # GTK3 theme matching home/common.nix's adw-gtk3-dark so GTK3 Flatpaks
        # do not fall back to stock light Adwaita.
        "org.gtk.Gtk3theme.adw-gtk3-dark"
      ];

      # A rebuild installs what is missing, but never upgrades. Upgrading at
      # activation would make `nixos-rebuild switch` network-dependent and
      # non-idempotent; the weekly timer below does the upgrading instead.
      update.onActivation = false;

      # Runtimes under /var/lib/flatpak are outside the Nix store, so no Nix
      # GC ever reclaims them. This drops the ones no installed app needs.
      uninstallUnused = true;

      # Flatpak strips the session environment and gives each app its own
      # dconf/GSettings, so the compositor's cursor theme has to be named again
      # here, and XCURSOR_PATH must point into a directory that exists *inside*
      # the sandbox. flatpak binds /run/current-system/sw/share/icons (the
      # system profile, with the store paths its symlinks point at) and
      # ~/.local/share/icons as /run/host/user-share/icons. The theme in
      # home/common.nix lives in the home profile, which nothing binds — hence
      # the system copy below.
      #
      # Sockets: Wayland only. A leading `!` subtracts a permission even when
      # the app's own manifest asks for it, which is what keeps XWayland
      # clients from being blurred by the compositor's fractional scaling. An
      # app with no Wayland support gets no window; give that one an override:
      #   overrides.settings."app.id".Context.sockets = [ "x11" ];
      #
      # GTK/Qt colour parity: Caelestia CLI writes ~/.config/gtk-{3,4}.0/gtk.css
      # as real files at runtime (not Home Manager store symlinks), so binding
      # those two directories read-only lets GTK Flatpaks pick up the palette
      # alongside `org.gtk.Gtk3theme.adw-gtk3-dark` above.
      overrides.settings = {
        global = {
          Context = {
            sockets = [
              "wayland"
              "!x11"
              "!fallback-x11"
            ];
            filesystems = [
              "xdg-config/gtk-3.0:ro"
              "xdg-config/gtk-4.0:ro"
            ];
          };
          Environment = {
            XCURSOR_THEME = "BreezeX-RosePine-Linux";
            XCURSOR_SIZE = "24";
            XCURSOR_PATH = "/run/host/user-share/icons:/run/host/share/icons";
            # Prefer Wayland when the socket is present, and fall back cleanly
            # for apps granted `x11` or `fallback-x11` below.
            ELECTRON_OZONE_PLATFORM_HINT = "auto";
          };
        };

        # Proton Pass is the one exception to the Wayland-only rule: its
        # manifest asks for the X11 socket for arboard, the clipboard library,
        # even though Electron renders on Wayland. Without it, copying
        # credentials fails. App overrides win over `global` in flatpak's
        # permission merge, so this re-adds x11 for Pass alone — Mail and the
        # VPN do not get it.
        "me.proton.Pass".Context.sockets = [
          "wayland"
          "x11"
        ];

        # Signal's Flatpak wrapper does not force the Wayland backend, and
        # its manifest asks for fallback-x11 for calls and screen sharing.
        # Allow both sockets; Electron picks what it can use.
        "org.signal.Signal".Context.sockets = [
          "wayland"
          "x11"
        ];

        # Element's manifest requires X11, and its wrapper only enables
        # Wayland when the socket is present. Both are allowed so the wrapper
        # can choose Wayland and still fall back for call/window features.
        #
        # Electron's safeStorage needs the Secret Service to use the host
        # keyring. Flathub's manifest deliberately omits it, so without this
        # grant Element falls back to basic_text and warns on launch. The
        # backend still has to be selected once with
        # `flatpak run im.riot.Riot --password-store=gnome-libsecret`.
        "im.riot.Riot" = {
          Context.sockets = [
            "wayland"
            "x11"
          ];
          "Session Bus Policy" = {
            "org.freedesktop.secrets" = "talk";
          };
        };

        # Obsidian's wrapper enables Wayland when the socket exists; fallback
        # keeps it usable if Electron cannot take the Wayland path.
        "md.obsidian.Obsidian".Context.sockets = [
          "wayland"
          "fallback-x11"
        ];

        # TIDAL Hi-Fi's run script forces `--ozone-platform=wayland` whenever
        # the Wayland socket is present. Fallback only matters if it is not.
        "com.mastermindzh.tidal-hifi".Context.sockets = [
          "wayland"
          "fallback-x11"
        ];
      };
    };

    # Cursor and icon themes, system-side: that is the copy the sandbox can
    # see under /run/host/share/icons (see above). Home Manager's copy still
    # serves the compositor and native apps; these exist for Flatpak.
    environment.systemPackages = with pkgs; [
      rose-pine-cursor
      papirus-icon-theme
    ];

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

    # The auto-update half: everything in the system installation, declared or
    # installed by hand, because nix-flatpak's own `update.auto` timer only
    # walks `services.flatpak.packages`. Runs as root, so it is the system
    # installation; apps installed with `--user` would need a user timer.
    systemd.services.flatpak-autoupdate = {
      description = "Update installed Flatpak applications";
      serviceConfig = {
        Type = "oneshot";
        TimeoutStartSec = "1h";
        ExecStart = [
          "${pkgs.flatpak}/bin/flatpak update --system --noninteractive -y"
          "${pkgs.flatpak}/bin/flatpak uninstall --system --unused --noninteractive -y"
        ];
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
}
