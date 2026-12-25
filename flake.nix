{
  description = "sunflake — dendritic NixOS configuration (flake-parts + import-tree)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.05";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    import-tree.url = "github:denful/import-tree"; # auto-imports modules/

    # Declarative secrets: the encrypted YAML lives in secrets/, the age key
    # stays on root at /var/lib/sops-nix/key.txt. See modules/features/sops.
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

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
      # Upstream's quickshell input points at git.outfoxxed.me, which now
      # answers 401 and makes git prompt for a username. The same revisions
      # are public on GitHub; keep the locked revision, just change the forge.
      # Restate the nixpkgs follows because overriding the nested input drops
      # upstream's follows declaration.
      inputs.quickshell = {
        url = "github:outfoxxed/quickshell";
        inputs.nixpkgs.follows = "nixpkgs";
      };
    };

    # Zen Browser, which nixpkgs does not carry — the init PR,
    # NixOS/nixpkgs#363992, is still open — so the browser comes from a flake.
    # Its home-manager module wraps *our* home-manager's own Firefox module, and
    # the package is wrapped with *our* nixpkgs' wrapFirefox, hence both
    # `follows`: one closure, and no version skew between the wrapper and the
    # module it is built against. If a bump breaks the build, drop the
    # home-manager follows first (it is the version-sensitive one), then nixpkgs.
    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # bonsai: the local-first knowledge store (CLI + MCP + viewer). A Rust
    # workspace packaged by its own flake; consumed here as an input like
    # caelestia/zen-browser. `follows` keeps one nixpkgs closure; its crane
    # input is a pure library (no inputs), so nothing else follows.
    bonsai = {
      url = "github:ineptalchemist/BONSAI";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hermes-agent.url = "github:NousResearch/hermes-agent";

    # albedo: the Albedo harness, pinned as a flake input and installed as a
    # home package only (programs.albedo.enable) — its daemon and settings
    # management stay out. Its flake declares extra cache substituters
    # (albedo.cachix.org, tg.cachix.org); nix prompts before honouring those.
    albedo.url = "git+https://tangled.org/okami.mom/albedo";

    # Agent skills as flake outputs: riglets/ + rigup.toml define a "rig" that
    # packages documentation and tools for an agent harness. Purely additive —
    # it builds a separate artifact and changes no existing output.
    #
    # Two things it brings that are worth knowing: its own nixpkgs-unstable, and
    # a nixConfig asking to trust cache.numtide.com as an extra substituter (nix
    # prompts before honouring that).
    rigup.url = "github:YPares/rigup.nix";

    # buddybox: the bubblewrap sandbox library plus the `sandbox` and `opencode`
    # riglets every buddy rig composes. Imported rather than vendored, so a fix
    # there reaches every buddy without a copy. Private, so a machine evaluating
    # this flake needs an `access-tokens` entry for github.com in its nix.conf;
    # `sunflake-auth` maintains it from the read-only PAT in secrets/.
    # Main carries the OpenCode 2.2.5 bump; the terminal-loader bind lives in
    # modules/features/ricebuddy, not here.
    buddybox = {
      url = "github:ineptalchemist/buddybox";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rigup.follows = "rigup";
    };

    # The four buddy rigs. Each owns its domain riglets; sunflake only
    # integrates them, because the launchers need host context (state dirs,
    # ports, binds, the host agent's entrypoint). `follows` keeps one nixpkgs,
    # one rigup and one buddybox in the lock.
    ricebuddy = {
      url = "github:ineptalchemist/ricebuddy";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rigup.follows = "rigup";
      inputs.buddybox.follows = "buddybox";
      inputs.bonsai.follows = "bonsai";
    };
    codebuddy = {
      url = "github:ineptalchemist/codebuddy";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rigup.follows = "rigup";
      inputs.buddybox.follows = "buddybox";
      inputs.bonsai.follows = "bonsai";
    };
    notebuddy = {
      url = "github:ineptalchemist/notebuddy";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rigup.follows = "rigup";
      inputs.buddybox.follows = "buddybox";
      inputs.bonsai.follows = "bonsai";
    };
    rootbuddy = {
      url = "github:ineptalchemist/rootbuddy";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rigup.follows = "rigup";
      inputs.buddybox.follows = "buddybox";
      inputs.bonsai.follows = "bonsai";
    };

    # Declarative disk layout: LUKS + btrfs subvolumes encoded in the repo, so a
    # reinstall is reviewable and repeatable. Destructive — run only from the
    # installer, never against a live system.
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Secure Boot: signs the boot chain with keys in /var/lib/sbctl and installs
    # one UKI per generation. Pinned to the release tag; autoGenerateKeys and
    # autoEnrollKeys let the installer leave enrollment to the first boot.
    lanzaboote = {
      url = "github:nix-community/lanzaboote/v1.2.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative Flatpak management: nixpkgs' `services.flatpak` installs the
    # tool but manages no apps. This module adds `services.flatpak.packages`,
    # `remotes` and `overrides`, plus the activation service that installs them.
    # Pinned to the release tag — upstream documents `main` as unstable.
    # Deliberately no `follows`: the flake declares no inputs at all, so it
    # brings no second nixpkgs and there is nothing to follow.
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=v0.8.0";
  };

  outputs =
    inputs:
    let
      # rigup is a flake-as-function: calling it resolves riglets/ and
      # rigup.toml and contributes `riglets` and `rigs.<system>.<name>`.
      rig = inputs.rigup {
        inherit inputs;
        projectUri = "ineptalchemist/sunflake";
      };
    in
    inputs.nixpkgs.lib.recursiveUpdate rig (
      inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules)
    );
}
