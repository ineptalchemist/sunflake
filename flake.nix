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

    # --- the desktop shell ---------------------------------------------------
    # Caelestia ships its own home-manager module — the shell as a systemd
    # user service plus declarative settings — and packaging never ships the
    # module, so this is an input rather than a nixpkgs package. (nixpkgs has
    # `caelestia-shell` on nixos-unstable only, which is a separate route.)
    #
    # Consequences of taking it, all deliberate:
    #   * it brings its own nixpkgs (nixos-unstable), so the shell's Qt stack
    #     is a second, parallel closure;
    #   * its `quickshell` input tracks refs/heads/master, pinned only by our
    #     flake.lock — so `nix flake update` moves Quickshell, and the shell
    #     with it. That is also what keeps Hyprland/Quickshell/Caelestia in
    #     step, which is the failure mode to avoid: see the README.
    #   * its default `package` therefore builds Quickshell from source.
    #     Overriding `programs.caelestia.package` is the lever if that is
    #     unwanted (see home/caelestia.nix).
    # `inputs.nixpkgs.follows = "nixpkgs"` was considered to collapse the
    # second nixpkgs and rejected: it would build their package against 26.05
    # instead of the version they test against.
    caelestia.url = "github:caelestia-dots/shell";
  };

  outputs = inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; }
      (inputs.import-tree ./modules);
}
