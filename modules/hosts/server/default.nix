# One host = one flake output. Build with:
# `sudo nixos-rebuild switch --flake .#server`.
{ self, inputs, ... }: {
  flake.nixosConfigurations.server = inputs.nixpkgs.lib.nixosSystem {
    specialArgs = { inherit inputs; };
    modules = [
      # Headless baseline: core and the shell layer. No desktop, no GUI
      # features.
      self.nixosModules.core

      # fish + starship + direnv, system-side. The Home Manager half is
      # `home/shell.nix`, instantiated as `user@server` in
      # modules/home-manager.nix — the server is not exclusively root's.
      self.nixosModules.shell

      # System-wide git config (/etc/gitconfig): delta as the pager, on every
      # account. The user layer (~/.gitconfig) stays writable for
      # `gh auth setup-git` and the identity — never declare it in Home Manager.
      self.nixosModules.git

      # `rebuild` — system + home switches. Its launcher entries are inert
      # without a desktop; the command is the point, so the home half travels
      # with the machine that now has a home config.
      self.nixosModules.rebuild

      self.nixosModules.serverConfiguration
    ];
  };
}
