# One registry for the sandboxed buddies.
#
# Both `modules/features/buddy` (the human-facing wrappers and the workspace)
# and `modules/features/ricebuddy` (the inner `<name>-sandbox` launchers) read
# it, so a fourth buddy is one edit here. The leading `_` keeps import-tree from
# importing it as a flake-parts module.
{
  shared = "/srv/buddy/shared";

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

  # state = /srv/buddy/<name>: its `home/` is the sandbox $HOME, and
  # `repositories/` holds every checkout it may edit. `defaultRepo` names one of
  # those checkouts; it is the sandbox's cwd. A buddy owns its whole tree, and
  # can read (not write) the others'. `notes = true` binds /srv/buddy/notes.
  buddies = [
    {
      name = "ricebuddy";
      port = 50974;
      defaultRepo = "sunflake";
    }
    {
      name = "codebuddy";
      port = 50975;
      defaultRepo = "portfolio";
    }
    {
      name = "notebuddy";
      port = 50976;
      defaultRepo = "notebuddy";
      notes = true;
    }
  ];
}
