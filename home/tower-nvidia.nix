# Home config for `tower-nvidia` only.
{ ... }: {
  # Must match the NixOS account in modules/hosts/tower-nvidia/configuration.nix.
  home.username = "user";
  home.homeDirectory = "/home/user";

  # Desktop apps, shell config and dotfiles specific to tower go here.
}
