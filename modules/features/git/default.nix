# System-wide git settings — the layer every account inherits.
#
# Git reads three config layers: /etc/gitconfig (this one), the user's
# ~/.gitconfig or ~/.config/git/config, then the repository. Only the system
# layer belongs in this tree: it is identical on every host and read-only,
# while the user layer must stay writable because `gh auth setup-git` writes
# the credential helper there and `git config --global` puts the identity
# there.
#
# `programs.git` in Home Manager is deliberately absent: it claims
# ~/.config/git/config as a store symlink, which is what made
# `gh auth setup-git` fail with "Read-only file system". The pager it was
# enabled for is declared here instead.
#
# The settings mirror what Home Manager's delta integration used to write, so
# the pager behaves identically. `delta` is installed here rather than in
# modules/system/cli because it exists for this configuration — the toolbelt
# module is for tools that need none.
{ ... }: {
  flake.nixosModules.git = { pkgs, lib, ... }: {
    key = "sunflake:git";

    environment.systemPackages = [ pkgs.delta ];

    environment.etc."gitconfig".text = ''
      [interactive]
          diffFilter = ${lib.getExe pkgs.delta} --color-only
      [pager]
          blame = ${lib.getExe pkgs.delta}
          diff  = ${lib.getExe pkgs.delta}
          log   = ${lib.getExe pkgs.delta}
          show  = ${lib.getExe pkgs.delta}
    '';
  };
}
