# One host = one flake output. Build with:
# `sudo nixos-rebuild switch --flake .#server`.
{ self, inputs, ... }: {
  flake.nixosConfigurations.server = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit inputs; };
    modules = [
      # Bare headless baseline: no desktop, no GUI features.
      self.nixosModules.core

      self.nixosModules.serverConfiguration
    ];
  };
}
