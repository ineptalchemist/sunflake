# OpenCode on the host, wired to this repo's rig.
#
# The rig's entrypoint, not plain `opencode`: it launches the harness with a
# config generated from the rig, so the agent starts with the riglets in
# `riglets/` as context and with `bash` pre-allowed for exactly the tools the rig
# ships.
#
# No credentials are shipped, deliberately — a first run needs
# `opencode auth login` (or a local model).
{ self, ... }: {
  flake.nixosModules.opencode = { pkgs, ... }: {
    key = "sunflake:opencode";

    environment.systemPackages = [
      self.rigs.${pkgs.stdenv.hostPlatform.system}.sunflake-rig.entrypoint
    ];
  };
}
