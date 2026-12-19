# Storage policy for a host without an encrypted vault.
#
# `storage` (default.nix) is the policy for hosts that have one: it keeps the
# vault out of stage 1 and mounts /data on demand. A host with no vault has
# nothing to keep out, so it imports this instead and declares neither a
# crypttab entry nor a /data mount.
#
# Import exactly one of the two: a host with a vault must import `storage` (its
# crypttab entry is then noauto), and a plain host declares no vault or /data at
# all. This module is the explicit marker for the second case.
{ ... }:
{
  flake.nixosModules.storagePlain = { ... }: {
    key = "sunflake:storage-plain";
  };
}
