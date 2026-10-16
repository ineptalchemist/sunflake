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
    # module, so this is an input rather than a nixpkgs package. (nixpkgs
    # carries the package on nixos-unstable only, which is a separate route.)
    #
    # `nixpkgs.follows` is set deliberately, reversing an earlier decision to
    # leave it off. Reason for the reversal, measured 2026-10-16: the two
    # branches agree on everything the shell compiles against — qt6.qtbase
    # 6.11.2, hyprland-qt-support 0.1.0, hyprland-qtutils 0.1.5 — so there is
    # no Qt stack to protect. The one difference is Hyprland, and the shell
    # consumes that as a runtime PATH dependency rather than a link. Following
    # therefore drops a whole second nixos-unstable closure (~3.8 GiB) and
    # makes the `hyprctl` on the shell's PATH the same Hyprland version as the
    # compositor running the session — which is the drift this avoids.
    #
    # Trade accepted: their package is now built against 26.05 instead of the
    # nixpkgs upstream tests against. If it ever fails to build, deleting the
    # follows line restores their own nixpkgs.
    #
    # True either way:
    #   * its `quickshell` input tracks refs/heads/master, pinned only by our
    #     flake.lock — so `nix flake update` moves Quickshell, and the shell
    #     with it. That is also what keeps Hyprland/Quickshell/Caelestia in
    #     step, which is the failure mode to avoid: see the README.
    #   * its default `package` builds Quickshell from source. Overriding
    #     `programs.caelestia.package` is the lever if that is unwanted
    #     (see home/caelestia.nix).
    caelestia = {
      url = "github:caelestia-dots/shell";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
