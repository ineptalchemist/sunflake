# Riglet: mcp-nixos, an MCP server for querying nixpkgs packages, NixOS options,
# FlakeHub, the binary cache and NixHub version history.
#
# Pinned from nixpkgs rather than run through `uvx`, which is how this workspace
# runs it on the WSL box. The rig's premise is that a tool comes from the store at
# a known version, not fetched at first use.
_:
{ pkgs, ... }:
{
  config.mcpServers.mcp-nixos.command = pkgs.mcp-nixos;

  config.riglets.mcp-nixos.meta = {
    description = "Query nixpkgs packages, NixOS options, FlakeHub and NixHub version history";
    intent = "base";
    disclosure = "none";
    status = "experimental";
    version = "0.1.0";
  };
}
