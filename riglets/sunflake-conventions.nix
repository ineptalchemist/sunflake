# Riglet: sunflake's own conventions.
#
# The one thing rigup cannot know about this tree: how it is laid out, the rules
# that make an edit silently not apply, and the 26.05 specifics that have already
# bitten here. The generic NixOS module guidance lives in the `nix-module-system`
# riglet from the rigup input.
self:
{
  pkgs,
  lib,
  config,
  riglib,
  ...
}:
{
  config.riglets.sunflake-conventions = {
    meta = {
      description = "Work in the sunflake repository: the dendritic module tree, the check loop, and the traps that make an edit silently not apply";
      intent = "sourcebook";
      disclosure = lib.mkDefault "lazy";
      status = "stable";
      version = "0.1.0";
      keywords = [
        "sunflake"
        "dendritic"
        "import-tree"
        "flake-parts"
        "nixos"
        "caelestia"
        "hyprland"
        "conventions"
      ];
      whenToUse = [
        "editing the sunflake NixOS configuration"
        "adding a module, host, bundle or feature to sunflake"
        "changing the Hyprland or Caelestia configuration"
        "a change to sunflake does not appear to take effect"
        "installing sunflake on a machine for the first time"
      ];
    };

    docs = ./docs/sunflake-conventions;

    tools.unwrapped = [
      pkgs.statix
      pkgs.deadnix
    ];
  };
}
