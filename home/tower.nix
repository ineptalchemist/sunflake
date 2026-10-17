# Home config for `tower` only.
{ ... }: {
  # Must match the NixOS account in modules/hosts/tower/configuration.nix.
  home.username = "oca";
  home.homeDirectory = "/home/oca";

  # Desktop apps, shell config and dotfiles specific to tower go here.
}
