# Home config for `portable` only.
{ ... }: {
  # Must match the NixOS account in modules/hosts/portable/configuration.nix.
  home.username = "user";
  home.homeDirectory = "/home/user";

  # Laptop-specific shell config and dotfiles go here.
}
