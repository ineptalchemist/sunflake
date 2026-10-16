# The graphics stack a compositor needs: mesa, the GL/EGL loaders, VA-API
# plumbing and the udev rules that make /dev/dri usable.
#
# Vendor drivers deliberately are NOT here — they are per-machine. tower's
# NVIDIA setup lives in its host configuration; an Intel or AMD iGPU is
# covered by mesa alone unless hardware video decode is wanted.
{ ... }: {
  flake.nixosModules.graphics = { ... }: {
    key = "sunflake:graphics";

    # Off by default and nothing else turns it on, so without this line a
    # compositor has no working GL/EGL to draw with. It also brings the
    # udev/group plumbing for the DRM devices.
    hardware.graphics.enable = true;

    # Hardware video decode (VA-API) is a vendor package, added per host:
    #   Intel Gen9+      hardware.graphics.extraPackages = [ pkgs.intel-media-driver ];
    #   AMD              hardware.graphics.extraPackages = [ pkgs.mesa ];   # already via mesa
    #   NVIDIA           arrives with hardware.nvidia (nvidia-vaapi-driver),
    #                    but needs NVD_BACKEND=direct in the session env
  };
}
