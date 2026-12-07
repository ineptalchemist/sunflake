# Podman: daemonless, rootless OCI container runtime.
#
# Provides `podman` plus a `docker` CLI shim (`dockerCompat = true`) so tools
# expecting Docker (including Hermes's `terminal.backend: docker`) work without
# a root-equivalent `docker` group or background `dockerd`.
#
# Intentionally leaves `dockerSocket.enable` off: the system-wide Docker socket
# grants root-equivalent access via the `podman` group. Rootless containers run
# in the calling user's own namespace (paired with `autoSubUidGidRange = true`
# on the human account).
{ ... }: {
  flake.nixosModules.podman = { pkgs, ... }: {
    key = "sunflake:podman";

    virtualisation.podman = {
      enable = true;
      dockerCompat = true;
      defaultNetwork.settings.dns_enabled = true;
      autoPrune.enable = true;
    };

    environment.systemPackages = [ pkgs.podman-compose ];
  };
}
