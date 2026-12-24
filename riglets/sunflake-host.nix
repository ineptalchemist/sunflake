# Riglet: sunflake-host -- the host agent's own context.
#
# `nixos-rig` (ricebuddy) carries the NixOS-domain knowledge and the generic
# playbooks, and the sandboxed ricebuddy shares it. This riglet is for what only
# the host agent should see: it runs unsandboxed as the human, can reach the
# live session, the user systemd manager, sudo and the repos the sandbox cannot
# mount. Keep host-only instructions here, never in `nixos-rig`.
self:
{ lib, ... }:
{
  config.riglets.sunflake-host = {
    meta = {
      description = "You are the sunflake host agent: OpenCode as `orcus` (uid 3001) — unsandboxed, with the journal, KVM, every project checkout and the shared workspace, but no human session, keyring or sudo";
      intent = "playbook";
      disclosure = lib.mkDefault "lazy";
      status = "experimental";
      version = "0.1.0";
      keywords = [
        "host"
        "sunflake"
        "agent"
      ];
      whenToUse = [
        "deciding whether a task belongs to the host agent or a sandboxed buddy"
        "a step needs the system journal, KVM, or a checkout outside a buddy's binds"
      ];
    };

    docs = ./docs/sunflake-host;
  };
}
