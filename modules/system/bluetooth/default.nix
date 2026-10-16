# Bluetooth. `bluez` and `bluetoothctl` come with the module; a graphical
# manager belongs with the desktop shell.
{ ... }: {
  flake.nixosModules.bluetooth = { ... }: {
    key = "sunflake:bluetooth";

    hardware.bluetooth.enable = true;

    # Do not enable `hardware.bluetooth.hsphfpd` — it is asserted against, and
    # WirePlumber conflicts with it.
  };
}
