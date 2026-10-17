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
}
