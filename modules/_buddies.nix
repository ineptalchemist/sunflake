# One registry for the sandboxed buddies.
#
# Both `modules/features/buddy` (the human-facing wrappers and the workspace)
# and `modules/features/ricebuddy` (the inner `<name>-sandbox` launchers) read
# it, so a fourth buddy is one edit here. The leading `_` keeps import-tree from
# importing this file as a flake-parts module.
{
  shared = "/srv/buddy/shared";

  # The shared lanes. `inbox` is read-only to the agents; the rest are writable.
  lanes = [
    "inbox"
    "outbox"
    "common"
    "tmp"
    "troubleshooting"
  ];

  # state = /srv/buddy/<name> (its `home/` is the sandbox $HOME); work = the
  # checkout the human seeds. `notes = true` binds /srv/buddy/notes read-write.
  buddies = [
    {
      name = "ricebuddy";
      port = 50974;
      notes = false;
    }
    {
      name = "codebuddy";
      port = 50975;
      notes = false;
    }
    {
      name = "notebuddy";
      port = 50976;
      notes = true;
    }
  ];
}
