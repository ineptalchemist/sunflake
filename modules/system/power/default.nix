# Laptop power and battery. Deliberately NOT part of the shared baseline: a
# mains-powered desktop wants none of it, and a headless server wants less.
# Only the machine that actually has a battery imports this.
{ ... }: {
  flake.nixosModules.power = { pkgs, ... }: {
    key = "sunflake:power";

    # Battery and AC state. Desktop shells read this to draw the battery
    # widget, and it is also what makes the machine suspend cleanly.
    services.upower.enable = true;

    # The "power saver / balanced / performance" switch, which shells usually
    # bind to a quick-settings tile. This is also NixOS's own choice for
    # machines with a battery.
    services.power-profiles-daemon.enable = true;

    # Backlight control, for the brightness keys to be bound to.
    environment.systemPackages = [ pkgs.brightnessctl ];

    # Do not also enable `services.tlp` or `services.auto-cpufreq`: the
    # power-profiles-daemon module asserts against both and the build fails.
    # Pick one strategy per machine, not two.
    #
    # Thermal management: modern Intel and AMD CPUs manage themselves through
    # PPD plus intel_pstate/amd_pstate. `services.thermald.enable = true;` is
    # for older Intel machines that actually run hot — not a default.
    #
    # `services.fwupd.enable = true;` installs firmware updates from LVFS.
    # Worth having on a laptop, but it is an update mechanism rather than a
    # prerequisite for anything.
    #
    # No swap is configured, so suspend works and hibernate does not. Add a
    # swap partition (or `zramSwap.enable = true;` for compressed RAM swap)
    # if hibernating matters.
  };
}
