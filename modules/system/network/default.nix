# Networking defaults.
#
# Hostnames are deliberately NOT set here — they belong to the host, in
# modules/hosts/<host>/configuration.nix.
{ ... }: {
  flake.nixosModules.network = { ... }: {
    key = "sunflake:network";

    # NetworkManager manages wifi, ethernet and VPN profiles. The older
    # `networking.wireless`/`interfaces` options conflict with it.
    networking.networkmanager.enable = true;

    # Firewall on, closed by default. Features that need a port open it
    # themselves; hosts open theirs in their configuration module.
    networking.firewall.enable = true;
  };
}
