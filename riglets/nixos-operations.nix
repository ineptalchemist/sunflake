# Riglet: NixOS system operations
#
# Converts the vendored nixos-operations OpenCode skill into a rigup riglet.
# Provides documentation and tooling for operating NixOS systems:
# rebuild modes, generations, rollback, upgrades, store cleaning,
# boot debugging, and service management.
#
# The full reference content lives in docs/nixos-operations/SKILL.md
# (vendored from projects/nubble/opencode-config/skills/nixos-operations/).
self:
{
  pkgs,
  system,
  lib,
  config,
  riglib,
  ...
}:
let
  inherit (lib) mkOption types;
in
{
  options.nixos-operations = {
    release = mkOption {
      type = types.str;
      description = "NixOS release channel (e.g. nixos-26.05, nixpkgs-unstable)";
      default = "nixos-26.05";
    };
    stateVersion = mkOption {
      type = types.str;
      description = "system.stateVersion for the target host";
      default = "26.05";
    };
    host = mkOption {
      type = types.str;
      description = "Target NixOS hostname (empty = current host)";
      default = "";
    };
    rebuildModes = mkOption {
      type = types.listOf types.str;
      description = "`nixos-rebuild` modes this riglet documents";
      default = [
        "dry-build"
        "build"
        "dry-activate"
        "test"
        "boot"
        "switch"
      ];
    };
  };

  config.riglets.nixos-operations = {
    meta = {
      description = "NixOS system operations: rebuild modes, generations, rollback, upgrades, store cleaning, boot debugging, and service management";
      intent = "sourcebook";
      disclosure = lib.mkDefault "lazy";
      status = "stable";
      version = "0.1.0";
      keywords = [
        "nixos"
        "nixos-rebuild"
        "rollback"
        "generations"
        "store-cleaning"
        "systemd"
        "boot"
      ];
      whenToUse = [
        "operating a NixOS system"
        "rebuilding or rolling back a NixOS host"
        "cleaning the Nix store"
        "debugging boot problems"
        "managing systemd services on NixOS"
      ];
    };
    docs = ./docs/nixos-operations;
    tools.wrapped = [ ];
    tools.unwrapped = [
      pkgs.nix
      pkgs.nix-index # provides `nix-locate`
    ];
  };
}
