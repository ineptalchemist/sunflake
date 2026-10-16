# Shared home config for every graphical host: the identity home-manager
# needs. This is a plain home-manager module (not a flake-parts one) and is
# only ever referenced from modules/home-manager.nix.
{ pkgs, ... }: {
  # Must match the NixOS account in modules/hosts/*/configuration.nix, or
  # home-manager manages files under the wrong path.
  home.username = "oca";
  home.homeDirectory = "/home/oca";

  # Pins which home-manager defaults are in effect — do not change it later.
  home.stateVersion = "26.05";

  # Programs that need no system-level packaging install on `home-manager
  # switch`, without a rebuild:
  # home.packages = with pkgs; [
  # ];
}
