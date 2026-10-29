# The agent rig is a flake output, and `nix flake check` does not follow it:
# flake-parts registers `rigs` as a top-level output, Nix warns
# `unknown flake output 'rigs'`, and a riglet whose doc path does not resolve or
# whose option does not exist builds nowhere in the loop.
#
# That matters because the rig is the one output whose *content* the sandboxed
# agent reads as instructions. A broken doc is not caught by a NixOS build; it
# is caught by building the rig. Exposing it as a check puts it in
# `nix flake check` and therefore in `rebuild check`, which is the loop the
# agent is allowed to run.
#
# Only the host agent's rig is named here: the three buddies' rigs come from
# their own flakes and their entrypoints are already pulled in by the launcher
# argv checks in `modules/features/ricebuddy`.
{ self, ... }:
{
  perSystem =
    { system, ... }:
    {
      checks.sunflake-rig = self.rigs.${system}.sunflake-rig.home;
    };
}
