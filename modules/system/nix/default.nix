# Nix daemon configuration.
{ ... }: {
  flake.nixosModules.nix = { ... }: {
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
  };
}
