# Hardware support shared by the hosts: firmware and microcode, nothing
# machine-specific (GPUs and their drivers live in modules/hosts/*).
{ ... }: {
  flake.nixosModules.hardware = { ... }: {
    key = "sunflake:hardware";

    # Redistributable firmware blobs — wifi, bluetooth, GPUs, NICs. Without
    # this a lot of laptop and desktop hardware simply has no driver.
    hardware.enableRedistributableFirmware = true;
  };
}
