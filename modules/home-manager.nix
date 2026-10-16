# Standalone home-manager wiring.
#
# The home-manager *user* configs live in home/ — deliberately NOT under
# modules/, because import-tree auto-imports everything there as flake-parts
# modules and would reject plain home-manager modules. This file instantiates
# them as `flake.homeConfigurations` and exposes the pinned home-manager CLI.
#
# `server` is headless and has no homeConfiguration; add one here if it ever
# wants shell config.
{ inputs, ... }: {
  flake.homeConfigurations = {
    "oca@tower" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        ../home/common.nix
        ../home/tower.nix
      ];
      extraSpecialArgs = { inherit inputs; };
    };

    "oca@portable" = inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      modules = [
        ../home/common.nix
        ../home/portable.nix
      ];
      extraSpecialArgs = { inherit inputs; };
    };
  };

  # The home-manager command, pinned to this flake's lockfile so it always
  # matches these configs:
  #   nix run .#home-manager -- switch --flake .#oca@tower
  perSystem = { system, ... }: {
    apps.home-manager = {
      type = "app";
      program = "${inputs.home-manager.packages.${system}.default}/bin/home-manager";
    };
  };
}
