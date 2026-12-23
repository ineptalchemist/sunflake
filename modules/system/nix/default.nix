# Nix daemon configuration.
{ ... }: {
  flake.nixosModules.nix = { inputs, ... }: {
    key = "sunflake:nix";

    # Flakes and the current CLI (`nix build`, `nix flake …`). Rebuilds use
    # `--flake`; without these the flag is rejected.
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];

    # Weekly store cleanup, keeping a month of history for rollbacks.
    nix.gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
    };

    # Keep the flake inputs' source trees in the system closure so the
    # GC above cannot evict them. Flake input *sources* are not otherwise
    # gc-rooted, so before this a weekly `nix-collect-garbage` would delete
    # them; the sandboxed agents evaluate this flake against the shared store
    # and may lack GitHub access, so the next fetch fails and the whole check
    # loop dies. These five are the only inputs under ineptalchemist — the rest
    # resolve from cache.nixos.org or a public fetch.
    #
    # `inputs` arrives via `specialArgs = { inherit inputs; }` in every host.
    system.extraDependencies = [
      inputs.buddybox.outPath
      inputs.ricebuddy.outPath
      inputs.codebuddy.outPath
      inputs.notebuddy.outPath
      inputs.rootbuddy.outPath
    ];

    # The sweep for paths written before `auto-optimise-store` existed (or by
    # builders that bypassed it). New paths are linked as they are added; this
    # periodically deduplicates the rest without making every build pay for it.
    nix.optimise = {
      automatic = true;
      dates = [ "weekly" ];
      persistent = true;
    };

    # De-duplicate identical store paths instead of leaving hard-linked
    # copies behind after every build.
    nix.settings.auto-optimise-store = true;

    # Binary caches declared by the pinned Albedo flake (see flake.nix), added
    # so Albedo builds on these hosts come from the project's cache instead of
    # compiling the Gleam workspace from source. Public keys are from the
    # albedo flake's nixConfig. extra-* keeps cache.nixos.org and its key.
    nix.settings.extra-substituters = [
      "https://albedo.cachix.org"
      "https://tg.cachix.org"
    ];
    nix.settings.extra-trusted-public-keys = [
      "albedo.cachix.org-1:IS9j0mxv++EvWfedcgFRTQFBUBL+H/ahWy0LzK67qJ0="
      "tg.cachix.org-1:e2ux5xNOJcVN2s4iA0+Q1Ptc50scVTx63EDRr8S6B+Q="
    ];

    # Keep the store from filling the disk between GC runs: automatic GC starts
    # at `min-free` and stops once free space is back above `max-free`. This
    # guards the store, not the agent workspace (no quotas there by design).
    nix.settings.min-free = 5 * 1024 * 1024 * 1024;
    nix.settings.max-free = 20 * 1024 * 1024 * 1024;

    # Lower the Nix daemon's CPU and I/O priority (which propagates to build
    # processes) so background rebuilds and sandbox check loops do not stutter
    # the compositor, audio or interactive shells.
    nix.daemonCPUSchedPolicy = "batch";
    nix.daemonIOSchedClass = "idle";
  };
}
