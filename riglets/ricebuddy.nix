# Riglet: the ricebuddy workflow on this NixOS tree.
#
# The buddybox `sandbox` riglet carries the containment; this carries what the
# NixOS work needs on top — the tree's rules, the privileged hand-off, and the
# host tooling that makes a change verifiable.
self:
{ lib, ... }:
{
  config.riglets.ricebuddy = {
    meta = {
      description = "The ricebuddy workflow on this tree: the privileged hand-off, the check loop, and where the rules live";
      intent = "playbook";
      disclosure = lib.mkDefault "eager";
      status = "experimental";
      version = "0.1.0";
      keywords = [
        "ricebuddy"
        "nixos"
        "nixos-rebuild"
        "home-manager"
        "sunflake"
      ];
      whenToUse = [
        "changing this NixOS configuration"
        "about to hand a change back to the human"
        "needing the tree's rules or the check loop"
      ];
    };

    docs = ./docs/ricebuddy;
  };
}
