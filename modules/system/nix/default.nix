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

    # Keep the private flake inputs' source trees in the system closure so the
    # GC above cannot evict them. Flake input *sources* are not otherwise
    # gc-rooted, so before this a weekly `nix-collect-garbage` would delete
    # them; the sandboxed agents evaluate this flake against the shared store
    # and hold no GitHub token, so the next fetch 404s and the whole check loop
    # dies (`buddybox/archive/…tar.gz` 404). These five are the only private
    # inputs — the rest resolve from public GitHub or cache.nixos.org.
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
