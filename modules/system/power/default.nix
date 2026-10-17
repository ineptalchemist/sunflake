# Laptop power: battery, backlight, power profiles, and the sleep state.
# `portable` only — a mains desktop wants none of it.
{ ... }: {
  flake.nixosModules.power = { pkgs, ... }: {
    key = "sunflake:power";

    services.upower.enable = true; # battery state; shells read it
    services.power-profiles-daemon.enable = true;

    # Do not also enable services.tlp or services.auto-cpufreq: the
    # power-profiles-daemon module asserts against both and the build fails.
    #
    # `s2idle` ("modern standby") is what this firmware selects, and it drains
    # while the lid is shut. `deep` is real S3, verified on the laptop to resume
    # cleanly, so lid-close sleep costs almost nothing and there is no reason to
    # carry a ≥RAM swap file and a hand-computed resume offset just to hibernate.
    # Check with `cat /sys/power/mem_sleep` — the bracketed state is the live one.
    boot.kernelParams = [ "mem_sleep_default=deep" ];

    # The stock critical-battery action is HybridSleep, which writes a hibernation
    # image; with no swap there is nowhere for it to go. PowerOff is the honest
    # action, and one of the three needing no extra opt-in — Suspend and Ignore
    # are what NixOS classes as risky critical actions.
    services.upower.criticalPowerAction = "PowerOff";
    systemd.sleep.settings.Sleep.AllowHibernation = "no";

    environment.systemPackages = [ pkgs.brightnessctl ];
  };
}
