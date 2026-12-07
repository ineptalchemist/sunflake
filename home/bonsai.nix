# bonsai: the local-first knowledge store, installed for the human.
#
# The package comes from the `bonsai` flake input (wired in flake.nix); the
# store is runtime state under $HOME (~/.local/share/bonsai/ and
# ~/.config/bonsai/), which
# stays outside Nix with bonsai as its only writer. The CLI is a per-user tool,
# so it lands here rather than in environment.systemPackages.
{ inputs, pkgs, ... }:
let
  bonsai = inputs.bonsai.packages.${pkgs.stdenv.hostPlatform.system}.bonsai;
  bonsai-viewer = inputs.bonsai.packages.${pkgs.stdenv.hostPlatform.system}.bonsai-viewer;
in
{
  home.packages = [
    bonsai
    bonsai-viewer # read-only local web UI (loopback by default)
    # `bonsai-mcp` is agent-facing (stdio MCP server) and is wired into a
    # buddy's MCP config, not the human's PATH.
  ];

  # Mirror tracked sources every 60 s, one instance per Trunk. A template unit
  # (`@`) must not set `Install.WantedBy` here — Home Manager would symlink
  # `timers.target.wants/bonsai-refresh@.timer` without an instance name, which
  # systemd rejects. Once a Trunk exists, enable an instance declaratively via
  # `systemd.user.timers."bonsai-refresh@<trunk>".Install.WantedBy = [ "timers.target" ];`
  # `%i` is the Trunk name; `--author system` is the mechanical mirror, never
  # `agent` (see contrib/systemd/ in the bonsai repo).
  systemd.user.services."bonsai-refresh@" = {
    Unit.Description = "bonsai tracked-note refresh (%i Trunk)";
    Service = {
      Type = "oneshot";
      ExecStart = "${bonsai}/bin/bonsai --trunk %i --author system refresh";
    };
  };

  systemd.user.timers."bonsai-refresh@" = {
    Unit.Description = "bonsai tracked-note refresh (%i Trunk)";
    Timer = {
      OnUnitActiveSec = "60s";
      AccuracySec = "15s";
      Unit = "bonsai-refresh@%i.service";
    };
  };
}
