# Ricebuddy: the agent in a bubblewrap sandbox, scoped to this repository.
#
# The sandbox is the `ricebuddy` flake input — imported rather than vendored, so
# its bwrap argv, init stage and argv check live in one place and a fix there
# reaches every consumer. What this module supplies is the part that is
# sunflake's:
#
#   * the agent — `ricebuddy-rig` from the ricebuddy input: the NixOS riglets
#     plus buddybox's `sandbox` notice and the `ricebuddy` workflow. The
#     `sandbox` riglet is what tells a sandboxed agent it has no `sudo`, no
#     keyring and no host `$HOME`; it is deliberately absent from the host rig,
#     where all three would be false.
#   * `hyprctl`, from *this* nixpkgs — it has to be the build the running
#     compositor talks to, and a tool declared in a riglet would come from
#     rigup's nixpkgs instead.
#   * the identity commits made in this repository carry.
#
# Everything else is buddybox's: the containment, the service port (50973), and
# the one-time copy of the host's OpenCode credentials. Read buddybox's README
# before touching the argv; in particular the six choices it documents as
# load-bearing, each of which was verified rather than assumed.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};

      # The rig the sandboxed agent runs, from the ricebuddy repo: its
      # `nixos-rig` plus buddybox's `sandbox` and the `ricebuddy` workflow.
      rig = inputs.ricebuddy.rigs.${system}.ricebuddy-rig;

      # What the sandbox needs beyond the rig's own tool root. Deliberately
      # short, and deliberately not in the riglet: `hyprctl` has to come from
      # this nixpkgs. `bashInteractive` is what the harness spawns for its shell
      # tool; its `sh` is what the launcher binds to /bin/sh.
      tools = pkgs.buildEnv {
        name = "ricebuddy-tools";
        paths = [
          pkgs.bashInteractive
          pkgs.hyprland
        ];
        pathsToLink = [ "/bin" ];
      };

      launcher = inputs.buddybox.lib.mkSandbox {
        inherit pkgs;

        # This is the ricebuddy buddy's launcher: keep its command name and
        # state path (the library defaults to `buddybox`).
        name = "ricebuddy";
        stateDir = "\${HOME}/.local/state/ricebuddy";

        agent = rig.entrypoint;
        extraPathEntries = [
          rig.toolRoot
          tools
        ];

        # `opencode auth export` runs on the host before the sandbox starts, so
        # the first launch does not need a login inside. The host's own rig is
        # the entrypoint the human's agent runs.
        hostAgent = self.rigs.${system}.sunflake-rig.entrypoint;

        gitIdentity = {
          name = "sunflake agent";
          email = "agent@sunflake.invalid";
        };

        defaultRepo = "\${HOME}/Projects/sunflake";
      };
    in
    {
      packages.ricebuddy = launcher;

      # ricebuddy's own check, instantiated here: it pins the argv this
      # instantiation produces (the pty bind, the read-only store, the two
      # session-socket masks, the rig on PATH, the service port, the TERM
      # fallback).
      checks.ricebuddy = inputs.buddybox.lib.mkSandboxCheck {
        inherit pkgs launcher;
        agentPath = rig.entrypoint;
        name = "ricebuddy";
      };
    };

  flake.nixosModules.ricebuddy = { pkgs, ... }: {
    key = "sunflake:ricebuddy";

    # Tower and portable only: the sandbox is for working on this repository on
    # a machine you are sitting at, and it wants a compositor's sockets.
    environment.systemPackages = [
      self.packages.${pkgs.stdenv.hostPlatform.system}.ricebuddy
    ];
  };
}
