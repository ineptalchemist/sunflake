# Shared home config for every graphical host: the identity home-manager
# needs. This is a plain home-manager module (not a flake-parts one) and is
# only ever referenced from modules/home-manager.nix.
{ pkgs, ... }: {
  # Must match the NixOS account in modules/hosts/*/configuration.nix, or
  # home-manager manages files under the wrong path.
  home.username = "oca";
  home.homeDirectory = "/home/oca";

  # Pins which home-manager defaults are in effect — do not change it later.
  home.stateVersion = "26.05";

  # Programs that need no system-level packaging install on `home-manager
  # switch`, without a rebuild:
  # home.packages = with pkgs; [
  # ];

  # --- session services ------------------------------------------------------
  # Things any Wayland session needs, which is why they live here rather than in
  # the compositor's own module.

  # A polkit *agent*. The daemon is on by default system-side, but with no
  # agent nothing ever puts a privilege prompt on screen, so anything needing
  # authorisation fails silently. nixpkgs has no module for one, so this mirrors
  # the unit the package itself ships (lib/systemd/user/hyprpolkitagent.service)
  # — same target, same WAYLAND_DISPLAY condition.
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

  # Clipboard history. home-manager owns a service for this and it already
  # targets `wayland.systemd.target`, so it lands on the same
  # graphical-session.target as everything else. `wl-clipboard`, the client
  # side, comes from modules/system/session.
  services.cliphist.enable = true;

  # Not included, deliberately: a notification daemon and a status bar — the
  # desktop shell provides both. A wallpaper daemon likewise.
}
