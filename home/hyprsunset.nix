# hyprsunset: the session's blue-light filter.
#
# The package ships its own user unit; Home Manager owns the copy here so the
# service is tied to the same session target as the shell and the polkit agent.
# The profiles live in home/hypr/hyprsunset.conf, which the compositor tree
# installs at ~/.config/hypr/hyprsunset.conf.
{ pkgs, ... }: {
  home.packages = [ pkgs.hyprsunset ];

  systemd.user.services.hyprsunset = {
    Unit = {
      Description = "Hyprsunset blue-light filter";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
      ConditionEnvironment = "WAYLAND_DISPLAY";
    };
    Service = {
      ExecStart = "${pkgs.hyprsunset}/bin/hyprsunset";
      Slice = "session.slice";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
