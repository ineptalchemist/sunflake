# Laptop power: battery, backlight, power profiles, and the sleep state.
# `portable` only — a mains desktop wants none of it.
{ ... }: {
  flake.nixosModules.power = { pkgs, ... }: {
    key = "sunflake:power";

    services.upower = {
      enable = true; # battery state; shells read it
      usePercentageForPolicy = true;

      # UPower's defaults are 20/5/2. Powering off at 2% leaves no margin and
      # deep-discharges the cell; 20/10/5 keeps a usable warning window and a
      # safer floor. The action is still PowerOff because there is no swap.
      percentageLow = 20;
      percentageCritical = 10;
      percentageAction = 5;
      criticalPowerAction = "PowerOff";
    };

    services.power-profiles-daemon.enable = true;

    # Laptop-specific logind policy. On AC the machine stays up with the lid
    # closed so a build, download or sync survives; on battery the generic
    # lid-suspend policy applies. The power key sleeps instead of powering off.
    services.logind.settings.Login = {
      HandleLidSwitchExternalPower = "ignore";
      HandlePowerKey = "suspend";
    };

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
    systemd.sleep.settings.Sleep.AllowHibernation = "no";

    environment.systemPackages = [ pkgs.brightnessctl ];
  };
}
