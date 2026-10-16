{
  description = "sunflake — dendritic NixOS configuration (flake-parts + import-tree)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    import-tree.url = "github:denful/import-tree"; # auto-imports modules/

    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Same nixpkgs as the system, so the two cannot disagree about a package.
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # The desktop shell's module and package; nixpkgs carries it on
    # nixos-unstable only. `follows` is deliberate — it drops a second
    # nixos-unstable closure and keeps the shell's hyprctl on the same Hyprland
    # as the compositor. Their `quickshell` input tracks master and is built
    # from source. If it ever fails to build, deleting the follows line restores
    # their own nixpkgs.
    caelestia = {
      url = "github:caelestia-dots/shell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
