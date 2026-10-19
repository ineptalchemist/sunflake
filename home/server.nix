# Home config for `server` only. No graphical half: `home/common.nix`,
# `home/hyprland.nix`, `home/caelestia.nix`, `home/browser.nix` and
# `home/proton.nix` are all imported by the graphical hosts instead.
#
# The server is not exclusively root's shell box — it gets `home/shell.nix`
# like the laptops, via the `user@server` entry in modules/home-manager.nix.
{ ... }: {
  # Must match the NixOS account in modules/hosts/server/configuration.nix.
  home.username = "user";
  home.homeDirectory = "/home/user";

  # `home/common.nix` normally carries this for the graphical hosts; it has to
  # be set wherever a standalone home config starts.
  home.stateVersion = "26.05";

  # Server-specific shell config and dotfiles go here.
}
