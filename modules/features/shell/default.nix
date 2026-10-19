# The shell layer: fish as the account's login shell, with direnv for
# per-directory environments. Every host imports it, `server` included — the
# shell is not part of the graphical layer.
#
# A feature rather than an addition to core because it bundles configuration of
# its own (`programs.fish`, `programs.direnv`), which is what core's comment
# reserves features/ for.
{ ... }: {
  flake.nixosModules.shell = { pkgs, ... }: {
    key = "sunflake:shell";

    programs.fish.enable = true;

    # `users.defaultUserShell` rather than `users.users.user.shell`: the option
    # is the declared default here (no host sets `useDefaultShell = false`), so
    # activation rewrites /etc/passwd from it and an account created earlier
    # moves off bash on the next switch. `pkgs.fish` is what the option wants —
    # it converts the package to a path itself.
    users.defaultUserShell = pkgs.fish;

    # Installs direnv, sources it in every interactive shell (fish integration
    # is on by default), and — also by default on this release — enables
    # nix-direnv, which is what makes `use flake` fast and cached.
    #
    # System level rather than Home Manager: the agent and root shells on
    # `server` want it too, and it must work when the home config is broken.
    programs.direnv.enable = true;
  };
}
