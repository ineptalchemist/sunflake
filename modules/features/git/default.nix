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
#
# The `safe.directory` entries are the one thing that could not stay
# per-account: the agents (orcus, buddy) work in the /agents/projects
# checkouts, which are owned by a different uid than whoever runs git
# against them, and git refuses a repo "owned by someone else" unless it is
# on the list. Listing all ten here keeps any account on the machine — the
# human switching back, orcus, the buddies inside their sandboxes — able to
# operate in a mixed-owner checkout without editing its own layer.
{ ... }:
let
  # Every checkout under /agents/projects (the agents' workspace).
  projects = [
    "sunflake"
    "ricebuddy"
    "buddybox"
    "sunflake-installer"
    "portfolio"
    "yapchat-design"
    "bonsai-appview"
    "codebuddy"
    "notebuddy"
    "rootbuddy"
  ];
in
{
  flake.nixosModules.git = { pkgs, lib, ... }: {
    key = "sunflake:git";

    environment.systemPackages = [ pkgs.delta ];

    environment.etc."gitconfig".text = lib.concatStringsSep "\n" (
      [ "[safe]" ]
      ++ map (repo: "    directory = /agents/projects/${repo}") projects
      ++ [
        ""
        "[interactive]"
        "    diffFilter = ${lib.getExe pkgs.delta} --color-only"
        "[pager]"
        "    blame = ${lib.getExe pkgs.delta}"
        "    diff  = ${lib.getExe pkgs.delta}"
        "    log   = ${lib.getExe pkgs.delta}"
        "    show  = ${lib.getExe pkgs.delta}"
      ]
    );
  };
}
