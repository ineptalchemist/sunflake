# Riglet: sunflake's declaration model.
#
# The conceptual layer the other sunflake riglets assume: what the flake is for,
# why the system and the home directory are separate closures, and why Flatpak is
# the one package source that is not Nix. The procedural detail — the check loop,
# the traps, the install sequence — lives in `sunflake-conventions` and
# `sunflake-install`.
self:
{
  pkgs,
  lib,
  config,
  riglib,
  ...
}:
{
  config.riglets.sunflake-architecture = {
    meta = {
      description = "How sunflake is declared: the flake as composition root, system and home as separate closures, and Flatpak as the one deliberate exception";
      intent = "sourcebook";
      disclosure = lib.mkDefault "lazy";
      status = "stable";
      version = "0.1.0";
      keywords = [
        "sunflake"
        "architecture"
        "flake-parts"
        "import-tree"
        "home-manager"
        "flatpak"
        "nix-flatpak"
        "closures"
        "declaration"
      ];
      whenToUse = [
        "explaining or reviewing how sunflake is put together"
        "deciding whether a setting belongs in the system or in home-manager"
        "changing modules/home-manager.nix or a home/*.nix module"
        "adding, removing or updating a Flatpak application"
        "understanding what nixos-rebuild switch and home-manager switch each do"
      ];
    };

    docs = ./docs/sunflake-architecture;
  };
}
