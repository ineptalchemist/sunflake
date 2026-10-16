# Networking defaults. Hostnames belong to the host, not here.
{ ... }: {
  flake.nixosModules.network = { ... }: {
    key = "sunflake:network";

    # Conflicts with the older `networking.wireless` / `networking.interfaces`.
    networking.networkmanager.enable = true;

    # Closed by default; features and hosts open what they need.
    networking.firewall.enable = true;
  };
}
