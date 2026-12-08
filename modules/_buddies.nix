# One registry for the sandboxed buddies.
#
# Both `modules/features/buddy` (the human-facing wrappers and the workspace)
# and `modules/features/ricebuddy` (the inner `<name>-sandbox` launchers) read
# it, so a fourth buddy is one edit here. The leading `_` keeps import-tree from
# importing this file as a flake-parts module.
{
  shared = "/srv/buddy/shared";

  # The shared lanes. `inbox` is read-only to the agents; the rest are writable.
  # `bonsai` is the shared knowledge store: its Trunk registry and store data
  # live here so every agent's bonsai-mcp reads and writes the same store.
  lanes = [
    "inbox"
    "outbox"
    "common"
    "tmp"
    "troubleshooting"
    "bonsai"
  ];

  # state = /srv/buddy/<name> (its `home/` is the sandbox $HOME). `work` is the
  # default checkout; a buddy that also edits its own rig lists both `work`
  # (the sandbox's cwd) and `repositories/<name>` here. `notes = true` binds
  # /srv/buddy/notes read-write.
  buddies = [
    {
      name = "ricebuddy";
      port = 50974;
      notes = false;
      # The host agent works on sunflake, its own rig and buddybox side by side.
      defaultRepo = "repositories/sunflake";
      repositories = [
        "repositories/sunflake"
        "repositories/ricebuddy"
        "repositories/buddybox"
      ];
    }
    {
      name = "codebuddy";
      port = 50975;
      notes = false;
      # Starts in `work`; the rig is a second checkout it can edit. The human
      # reviews and rebuilds — a sandbox has no push credentials.
      repositories = [
        "work"
        "repositories/codebuddy"
      ];
    }
    {
      name = "notebuddy";
      port = 50976;
      notes = true;
      repositories = [
        "work"
        "repositories/notebuddy"
      ];
    }
  ];
}
