# Bluetooth. `bluez` — and so `bluetoothctl` — comes in with the module, so
# there is nothing to add to systemPackages. A graphical manager (blueman) is
# a desktop-shell concern.
{ ... }: {
  flake.nixosModules.bluetooth = { ... }: {
    key = "sunflake:bluetooth";

    hardware.bluetooth.enable = true;

    # `powerOnBoot` already defaults to true. Set it false on a machine whose
    # adapter should stay off until something asks for it.
    # hardware.bluetooth.powerOnBoot = false;

    # Trap: this module asserts against `hardware.bluetooth.hsphfpd`, a
    # prototype that WirePlumber conflicts with. Do not enable it.
  };
}
