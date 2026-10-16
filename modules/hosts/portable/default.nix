# One host = one flake output. Build with:
# `sudo nixos-rebuild switch --flake .#portable`.
{ self, inputs, ... }: {
  flake.nixosConfigurations.portable = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit inputs; };
    modules = [
      self.nixosModules.core

      # Feature bundles go here as they are built.

      self.nixosModules.portableConfiguration

      # Per-model quirks (touchpad, sensors, kernel) for this exact laptop —
      # see github:NixOS/nixos-hardware for the model names:
      #   inputs.nixos-hardware.nixosModules.<model>
    ];
  };
}
