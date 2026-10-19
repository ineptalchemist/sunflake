# Standalone home-manager wiring.
#
# The home-manager *user* configs live in home/ — deliberately NOT under
# modules/, because import-tree auto-imports everything there as flake-parts
# modules and would reject plain home-manager modules. This file instantiates
# them as `flake.homeConfigurations` and exposes the pinned home-manager CLI.
#
# `server` is headless and has no homeConfiguration; add one here if it ever
# wants shell config.
#
# The desktop shell is the one thing here that does NOT come from nixpkgs:
# Caelestia's module is only available from their flake (nixpkgs carries the
# package on nixos-unstable, never the module), so it is imported from
# `inputs.caelestia` for the graphical hosts.
{ inputs, ... }:
# The shell has no border colour key upstream, and the colour it paints with is
# invisible on a dynamic scheme. This wraps their `with-cli` package with
# overlays/caelestia-border-color.nix, which does the `overrideAttrs` itself —
# so the package is imported here, not handed to an `overrideAttrs` twice.
#
# Applied here rather than per host because the shell is a *user* package: it is
# reached through programs.caelestia in home/caelestia.nix and no system module
# builds it.
#
# A `let` binding, not a sibling attribute of the module: flake-parts reads
# every top-level attribute here as its own flake output, so a binding beside
# `flake` is not in scope below and fails with "undefined variable".
let
  system = inputs.nixpkgs.legacyPackages.x86_64-linux.stdenv.hostPlatform.system;

  borderColourShell =
    import ./../overlays/caelestia-border-color.nix
      inputs.caelestia.packages.${system}.with-cli;
in
{
  flake.homeConfigurations = {
    "user@tower" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        inputs.caelestia.homeManagerModules.default
        ../home/common.nix
        ../home/hyprland.nix
        ../home/caelestia.nix
        ../home/browser.nix
        ../home/proton.nix
        ../home/tower.nix
      ];
      extraSpecialArgs = {
        inherit inputs borderColourShell;
      };
    };

    "user@portable" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        inputs.caelestia.homeManagerModules.default
        ../home/common.nix
        ../home/hyprland.nix
        ../home/caelestia.nix
        ../home/browser.nix
        ../home/proton.nix
        ../home/portable.nix
      ];
      extraSpecialArgs = {
        inherit inputs borderColourShell;
      };
    };
  };

  # The home-manager command, pinned to this flake's lockfile so it always
  # matches these configs:
  #   nix run .#home-manager -- switch --flake .#user@tower
  perSystem = { system, ... }: {
    apps.home-manager = {
      type = "app";
      program = "${inputs.home-manager.packages.${system}.default}/bin/home-manager";
    };
  };
}
