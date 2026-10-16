# One host = one flake output. The attribute name must match the hostname you
# build with: `sudo nixos-rebuild switch --flake .#tower`.
{ self, inputs, ... }: {
  flake.nixosConfigurations.tower = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit inputs; };
    modules = [
      # System baseline (hardware modules, boot, network, locale, nix).
      self.nixosModules.core

      # Feature bundles go here as they are built:
      #   self.nixosModules.desktop
      #   self.nixosModules.dev

      # Machine-specific configuration.
      self.nixosModules.towerConfiguration

      # Per-model quirks if ever needed:
      #   inputs.nixos-hardware.nixosModules.<model>
    ];
  };
}
