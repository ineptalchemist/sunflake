# Standalone home-manager wiring.
#
# The home-manager *user* configs live in home/ — deliberately NOT under
# modules/, because import-tree auto-imports everything there as flake-parts
# modules and would reject plain home-manager modules. This file instantiates
# them as `flake.homeConfigurations` and exposes the pinned home-manager CLI.
#
# All hosts have a configuration. `server` has one too — shell only
# (home/shell.nix + home/server.nix), none of the graphical modules.
#
# The desktop shell is the one thing here that does NOT come from nixpkgs:
# Caelestia's module is only available from their flake (nixpkgs carries the
# package on nixos-unstable, never the module), so it is imported from
# `inputs.caelestia` for the graphical hosts.
{ inputs, ... }: {
  flake.homeConfigurations = {
    "user@tower-amd" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        inputs.caelestia.homeManagerModules.default
        inputs.voxtype.homeManagerModules.default
        ../home/common.nix
        ../home/editor.nix
        ../home/hyprsunset.nix
        ../home/shell.nix
        ../home/wallpapers.nix
        ../home/hyprland.nix
        ../home/caelestia.nix
        ../home/browser.nix
        ../home/bonsai.nix
        ../home/cognee.nix
        ../home/voxtype.nix
        ../home/tower-amd.nix
      ];
      extraSpecialArgs = { inherit inputs; };
    };

    "user@tower-amd-plain" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        inputs.caelestia.homeManagerModules.default
        inputs.voxtype.homeManagerModules.default
        ../home/common.nix
        ../home/editor.nix
        ../home/hyprsunset.nix
        ../home/shell.nix
        ../home/wallpapers.nix
        ../home/hyprland.nix
        ../home/caelestia.nix
        ../home/browser.nix
        ../home/bonsai.nix
        ../home/cognee.nix
        ../home/voxtype.nix
        ../home/tower-amd-plain.nix
      ];
      extraSpecialArgs = { inherit inputs; };
    };

    "user@tower-nvidia" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        inputs.caelestia.homeManagerModules.default
        inputs.voxtype.homeManagerModules.default
        ../home/common.nix
        ../home/editor.nix
        ../home/hyprsunset.nix
        ../home/shell.nix
        ../home/wallpapers.nix
        ../home/hyprland.nix
        ../home/caelestia.nix
        ../home/browser.nix
        ../home/bonsai.nix
        ../home/cognee.nix
        ../home/voxtype.nix
        ../home/tower-nvidia.nix
      ];
      extraSpecialArgs = { inherit inputs; };
    };

    "user@portable" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        inputs.caelestia.homeManagerModules.default
        inputs.voxtype.homeManagerModules.default
        ../home/common.nix
        ../home/editor.nix
        ../home/hyprsunset.nix
        ../home/shell.nix
        ../home/wallpapers.nix
        ../home/hyprland.nix
        ../home/caelestia.nix
        ../home/browser.nix
        ../home/bonsai.nix
        ../home/cognee.nix
        ../home/voxtype.nix
        ../home/portable.nix
      ];
      extraSpecialArgs = { inherit inputs; };
    };

    "user@server" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        ../home/shell.nix
        ../home/server.nix
      ];
      extraSpecialArgs = { inherit inputs; };
    };
  };

  # The home-manager command, pinned to this flake's lockfile so it always
  # matches these configs:
  #   nix run .#home-manager -- switch --flake .#user@tower-amd
  perSystem = { system, ... }: {
    apps.home-manager = {
      type = "app";
      program = "${inputs.home-manager.packages.${system}.default}/bin/home-manager";
      meta.description = "Home Manager CLI pinned to this flake's lockfile";
    };
  };
}
