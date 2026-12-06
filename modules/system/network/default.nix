# Networking defaults. Hostnames belong to the host, not here.
{ ... }: {
  flake.nixosModules.network = { ... }: {
    key = "sunflake:network";

    # Conflicts with the older `networking.wireless` / `networking.interfaces`.
    networking.networkmanager.enable = true;

    # Closed by default; features and hosts open what they need.
    networking.firewall.enable = true;

    # Local caching stub resolver and per-interface split DNS (used when Proton
    # VPN brings tunnels up and down). MulticastDNS is off here because Avahi
    # owns UDP 5353 below; leaving both on makes resolved log a port conflict.
    services.resolved = {
      enable = true;
      settings.Resolve.MulticastDNS = false;
    };

    # `.local` mDNS hostname resolution (e.g. `server.local`, NAS devices and
    # network printers) via nss-mdns4. IPv6 mDNS stays off to avoid timeouts on
    # IPv4-only LAN responders.
    services.avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
    };
  };
}
