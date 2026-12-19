# Home config for `tower-amd-plain` only.
{ ... }: {
  # Must match the NixOS account in modules/hosts/tower-amd-plain/configuration.nix.
  home.username = "user";
  home.homeDirectory = "/home/user";

  # Desktop apps, shell config and dotfiles specific to tower go here.
}
