# Graphics stack for a compositor: mesa, GL/EGL, DRM udev rules.
#
# `hardware.graphics.enable` is off by default and nothing else turns it on.
# Vendor drivers are per-host; for VA-API an Intel Gen9+ iGPU wants
# `hardware.graphics.extraPackages = [ pkgs.intel-media-driver ]`.
{ ... }: {
  flake.nixosModules.graphics = { ... }: {
    key = "sunflake:graphics";

    hardware.graphics.enable = true;
  };
}
