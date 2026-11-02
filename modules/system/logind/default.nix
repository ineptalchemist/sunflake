# systemd-logind policy: lid, power key, sleep key and idle ownership.
#
# Caelestia owns the idle action (lock, DPMS off, suspend after its own
# timeouts). logind owns the hardware switches. Keeping both explicit stops a
# systemd default from silently changing what closing the lid or pressing the
# power button does.
{ ... }:
{
  flake.nixosModules.logind = { lib, ... }: {
    key = "sunflake:logind";

    services.logind.settings.Login = {
      # Closing the lid sleeps unless the machine is docked. `portable` adds
      # the AC exception in its power module (keep running while plugged in).
      HandleLidSwitch = lib.mkDefault "suspend";
      HandleLidSwitchDocked = lib.mkDefault "ignore";

      # The generic power-key policy is poweroff. `portable` overrides it to
      # suspend; a headless server should not sleep on a button press.
      HandlePowerKey = lib.mkDefault "poweroff";
      HandlePowerKeyLongPress = lib.mkDefault "poweroff";
      HandleSuspendKey = lib.mkDefault "suspend";

      # This tree has no swap and disables hibernation in modules/system/power.
      HandleHibernateKey = lib.mkDefault "ignore";

      # Caelestia's idle policy is the only idle action; do not give logind a
      # second one.
      IdleAction = lib.mkDefault "ignore";
    };
  };
}
