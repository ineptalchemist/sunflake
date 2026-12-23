# One registry for the sandboxed buddies.
#
# Both `modules/features/buddy` (the human-facing wrappers and the workspace)
# and `modules/features/ricebuddy` (the inner `<name>-sandbox` launchers) read
# it, so a fourth buddy is one edit here. The leading `_` keeps import-tree from
# importing it as a flake-parts module.
{
  # The @agents subvolume, mounted at /agents. Everything below lives there:
  # /agents/{orcus,buddies,projects,shared,notes}.
  root = "/agents";

  shared = "/agents/shared";

  # The shared lanes. `inbox` is read-only to the agents (the human's queue);
  # the rest are writable. `bonsai` is the shared knowledge store, so every
  # agent's bonsai-mcp reads and writes the same data. `logs` is append-only by
  # convention (one file per writer) and pruned at 90d; anything worth keeping
  # goes to bonsai.
  lanes = [
    "inbox"
    "outbox"
    "common"
    "tmp"
    "troubleshooting"
    "bonsai"
    "logs"
  ];

  # state = /agents/buddies/<name>: its `home/` is the sandbox $HOME. Source
  # checkouts live under /agents/projects/ (not per-buddy any more), named by
  # each buddy's `projects` list: those are bound read-write into its sandbox,
  # every other checkout read-only. `defaultRepo` names one of them; it is the
  # sandbox's cwd. `notes = true` binds /agents/notes.
  buddies = [
    {
      name = "ricebuddy";
      port = 50974;
      defaultRepo = "sunflake";
      projects = [
        "sunflake"
        "ricebuddy"
        "buddybox"
        "sunflake-installer"
      ];
    }
    {
      name = "codebuddy";
      port = 50975;
      defaultRepo = "portfolio";
      projects = [
        "portfolio"
        "yapchat-design"
        "bonsai-appview"
        "codebuddy"
      ];
    }
    {
      name = "notebuddy";
      port = 50976;
      defaultRepo = "notebuddy";
      notes = true;
      projects = [ "notebuddy" ];
    }
  ];
}
