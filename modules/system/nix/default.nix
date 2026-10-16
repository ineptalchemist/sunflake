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

    # De-duplicate identical store paths instead of leaving hard-linked
    # copies behind after every build.
    nix.settings.auto-optimise-store = true;
  };
}
