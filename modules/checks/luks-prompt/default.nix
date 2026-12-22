# Guards the LUKS passphrase prompt on the encrypted hosts: that it is
# visible, that it uses the same keyboard layout as the session, and that it
# cannot time out under someone's fingers.
#
# The policy and the evaluated facts are in docs/boot-prompt.md; the logic is
# in _facts.nix (a function of the host configurations, so _selftest.sh can
# feed it a deliberately broken one). This module is only the wiring: it reads
# every host's *actual* evaluated configuration, so a host that drifts alone
# fails here.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;
    in
    {
      checks.luks-prompt =
        (import ./_facts.nix {
          inherit pkgs lib;
          hosts = lib.mapAttrs (_: c: c.config) self.nixosConfigurations;
        }).check;
    };
}
