# Riglet: github -- the gh CLI for the host agent.
#
# gh comes from the host's system profile (the human's authenticated session);
# this riglet declares no tool for it, only the knowledge of the project's
# organization and the write conventions.
self:
{ lib, ... }:
{
  config.riglets.github = {
    meta = {
      description = "Read and act on GitHub from the host agent (gh): issues, PRs, the project board, with the human's own authenticated session";
      intent = "toolbox";
      disclosure = lib.mkDefault "lazy";
      status = "experimental";
      version = "0.1.0";
      keywords = [
        "github"
        "gh"
        "issues"
        "pull-requests"
        "projects"
      ];
      whenToUse = [
        "reading or updating the project's issues and board"
        "opening a PR or reviewing one"
      ];
    };

    docs = ./docs/github;
  };
}
