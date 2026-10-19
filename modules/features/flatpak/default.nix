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
      packages = [ ];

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
      # GTK/Qt colour parity is deliberately not attempted: the shell's
      # gtk.css and qtengine do not cross the sandbox boundary.
      overrides.settings.global = {
        Context.sockets = [
          "wayland"
          "!x11"
          "!fallback-x11"
        ];
        Environment = {
          XCURSOR_THEME = "BreezeX-RosePine-Linux";
          XCURSOR_SIZE = "24";
          XCURSOR_PATH = "/run/host/user-share/icons:/run/host/share/icons";
        };
      };
    };

    # The cursor theme again, system-side: that is the copy the sandbox can
    # see (see above). Home Manager's copy still serves the compositor and
    # every other app; this one exists for Flatpak.
    environment.systemPackages = [ pkgs.rose-pine-cursor ];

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
