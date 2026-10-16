{
  description = "sunflake — dendritic NixOS configuration (flake-parts + import-tree)";

  inputs = {
    # --- core ---------------------------------------------------------------
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

    # Composes the flake outputs; import-tree feeds it the modules/ tree.
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    # Auto-imports every .nix file under modules/ as a flake-parts module.
    # The repo lives at denful/import-tree (it was vic/ before the rename).
    import-tree.url = "github:denful/import-tree";

    # --- hosts --------------------------------------------------------------
    # Per-model quirks (kernel, touchpad, sensors). Unused until `portable`
    # names a model — see modules/hosts/portable/default.nix.
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # --- user config --------------------------------------------------------
    # Standalone home-manager, on the same nixpkgs as the system, so the two
    # can never disagree about a package. Wired to hosts in
    # modules/home-manager.nix; the configs themselves live in home/.
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # --- add when a feature actually needs it --------------------------------
    # Feature inputs (a browser flake, an app's own flake, nix-wrapper-modules,
    # sops-nix…) belong here, each pulled in by the module that uses it.
  };

  outputs = inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; }
      (inputs.import-tree ./modules);
}
