# Laptop power: battery, backlight, power profiles. `portable` only — a mains
# desktop wants none of it.
{ ... }: {
  flake.nixosModules.power = { pkgs, ... }: {
    key = "sunflake:power";

    services.upower.enable = true; # battery state; shells read it
    services.power-profiles-daemon.enable = true;

    # Do not also enable services.tlp or services.auto-cpufreq: the
    # power-profiles-daemon module asserts against both and the build fails.
    #
    # No swap is configured, so suspend works and hibernate does not.
    environment.systemPackages = [ pkgs.brightnessctl ];
  };
}
