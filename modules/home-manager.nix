# Standalone home-manager wiring.
#
# The home-manager *user* configs live in home/ — deliberately NOT under
# modules/, because import-tree auto-imports everything there as flake-parts
# modules and would reject plain home-manager modules. This file instantiates
# them as `flake.homeConfigurations` and exposes the pinned home-manager CLI.
#
# All hosts have a configuration. `server` has one too — shell only
# (home/shell.nix + home/server.nix), none of the graphical modules.
#
# Every graphical host gets two profiles:
#   * `user@<host>-desktop` — the base Hyprland + Caelestia desktop and its
#     everyday utilities. The installer prebuilds this smaller closure into the
#     target store so the first boot is a working desktop without compiling the
#     full agent/app suite inside the installer VM.
#   * `user@<host>` — the base desktop plus home/full.nix, editor, browser,
#     Bonsai and Cognee. `rebuild home` switches the same home-manager profile
#     to this full suite when the user wants it.
#
# The desktop shell is the one thing here that does NOT come from nixpkgs:
# Caelestia's module is only available from their flake (nixpkgs carries the
# package on nixos-unstable, never the module), so it is imported from
# `inputs.caelestia` for the graphical hosts.
{ inputs, ... }:
let
  mkHome =
    modules:
    inputs.home-manager.lib.homeManagerConfiguration {
      pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
      inherit modules;
      extraSpecialArgs = { inherit inputs; };
    };

  # The base desktop shared by both profiles. The host module is last only for
  # readability; module definitions merge regardless of order.
  desktopModules = hostModule: [
    inputs.caelestia.homeManagerModules.default
    ../home/desktop.nix
    ../home/hyprsunset.nix
    ../home/shell.nix
    ../home/wallpapers.nix
    ../home/hyprland.nix
    ../home/caelestia.nix
    hostModule
  ];

  # The full profile layers the optional app and agent suite on the base.
  fullModules =
    hostModule:
    [
      inputs.albedo.homeModules.default
      ../home/full.nix
      ../home/editor.nix
      ../home/browser.nix
      ../home/bonsai.nix
      ../home/cognee.nix
    ]
    ++ desktopModules hostModule;

  graphicalHosts = {
    tower-amd = ../home/tower-amd.nix;
    tower-amd-plain = ../home/tower-amd-plain.nix;
    tower-nvidia = ../home/tower-nvidia.nix;
    portable = ../home/portable.nix;
  };
in
{
  flake.homeConfigurations = {
    "user@server" = mkHome [
      ../home/shell.nix
      ../home/server.nix
    ];
  }
  // inputs.nixpkgs.lib.concatMapAttrs (name: hostModule: {
    "user@${name}-desktop" = mkHome (desktopModules hostModule);
    "user@${name}" = mkHome (fullModules hostModule);
  }) graphicalHosts;

  # The home-manager command, pinned to this flake's lockfile so it always
  # matches these configs:
  #   nix run .#home-manager -- switch --flake .#user@tower-amd
  perSystem = { system, ... }: {
    apps.home-manager = {
      type = "app";
      program = "${inputs.home-manager.packages.${system}.default}/bin/home-manager";
      meta.description = "Home Manager CLI pinned to this flake's lockfile";
    };
  };
}
