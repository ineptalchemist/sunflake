# `sunflake-auth` — one command to repair the GitHub token Nix uses to fetch
# sunflake's flake inputs (buddybox, ricebuddy, codebuddy, notebuddy,
# rootbuddy; all five repos are public now, the token avoids anon rate limits).
#
# Nix fetches them through an `access-tokens` entry for github.com in a nix.conf.
# That entry is a *copy*, and copies go stale: `gh auth login` rotates the
# interactive OAuth token, and a fine-grained PAT expires. The symptom is a
# rebuild that cannot fetch an input (HTTP 401/404/rate limit) while `gh` and
# `git` still work — they read the keyring live.
#
# The command makes the copy right again in the places Nix reads it:
#
#   ~/.config/nix/nix.conf              user  — `rebuild home`, `nix flake check`
#   /root/.config/nix/nix.conf          root  — `sudo nixos-rebuild switch`
#   /agents/orcus/.config/nix/nix.conf  orcus — the host/orchestrator account
#                                             (uid 3001), when it exists
#
# Preferred credential: the read-only fine-grained PAT stored in
# secrets/portable.yaml as `github-nix-token`. Failing that it uses the
# interactive `gh auth token` (bootstrap), and a `GITHUB_NIX_TOKEN` in the
# environment overrides both and is written back into sops (rotation).
#
# It is a system package, like `rebuild`, so it stays reachable when the home
# configuration is broken.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
    in
    {
      packages.sunflake-auth = pkgs.writeShellApplication {
        name = "sunflake-auth";
        runtimeInputs = with pkgs; [
          gh
          git
          nix
          coreutils
          gnugrep
          sops
        ];
        text = builtins.readFile ./sunflake-auth.sh;
        meta.description = "Repair the GitHub access token Nix uses for sunflake's flake inputs";
      };
    };

  flake.nixosModules.auth = { pkgs, ... }: {
    key = "sunflake:auth";

    environment.systemPackages = [
      self.packages.${pkgs.stdenv.hostPlatform.system}.sunflake-auth
    ];
  };
}
