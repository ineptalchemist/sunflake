# The three sandboxed buddies, each from its own rig repository.
#
# buddybox supplies the sandbox argv, the init stage and the argv check; each
# buddy repo supplies the rig (its instructions and tools); this module supplies
# the host context — state dir, port, bind map, the host agent's entrypoint.
# The launchers are named `<buddy>-sandbox`: the human-facing `<buddy>` command
# is the `machinectl` wrapper in modules/features/buddy.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;

      # `bashInteractive` is what the harness spawns for its shell tool; its
      # `sh` is what the launcher binds to /bin/sh.
      tools = pkgs.buildEnv {
        name = "buddy-tools";
        paths = [ pkgs.bashInteractive ];
        pathsToLink = [ "/bin" ];
      };

      # The shared bind map every buddy gets. `inbox` is read-only; the rest
      # are writable. The groups are created by modules/features/buddy.
      commonBinds = [
        {
          src = "/srv/buddy/shared/inbox";
          mode = "ro";
        }
        {
          src = "/srv/buddy/shared/outbox";
          mode = "rw";
        }
        {
          src = "/srv/buddy/shared/common";
          mode = "rw";
        }
        {
          src = "/srv/buddy/shared/tmp";
          mode = "rw";
        }
        {
          src = "/srv/buddy/shared/troubleshooting";
          mode = "rw";
        }
      ];

      # The three sandboxed buddies. `rootbuddy` is not here: it is not
      # sandboxed, and its host wiring is deferred.
      buddies = {
        ricebuddy = {
          rig = inputs.ricebuddy.rigs.${system}.ricebuddy-rig;
          port = 50974;
          extraBinds = [
            {
              src = "/srv/buddy/shared/ricebuddy";
              mode = "rw";
            }
          ];
        };
        codebuddy = {
          rig = inputs.codebuddy.rigs.${system}.codebuddy-rig;
          port = 50975;
          extraBinds = [
            {
              src = "/srv/buddy/shared/codebuddy";
              mode = "rw";
            }
          ];
        };
        notebuddy = {
          rig = inputs.notebuddy.rigs.${system}.notebuddy-rig;
          port = 50976;
          extraBinds = [
            {
              src = "/srv/buddy/shared/notebuddy";
              mode = "rw";
            }
            {
              src = "/srv/buddy/notes";
              mode = "rw";
            }
          ];
        };
      };

      mkLauncher =
        name: buddy:
        inputs.buddybox.lib.mkSandbox {
          inherit pkgs;

          name = "${name}-sandbox";
          agent = buddy.rig.entrypoint;
          extraPathEntries = [
            buddy.rig.toolRoot
            tools
          ];

          # `opencode auth export` runs on the host before the sandbox starts,
          # so the first launch needs no login inside.
          hostAgent = self.rigs.${system}.sunflake-rig.entrypoint;

          gitIdentity = {
            name = name;
            email = "${name}@sunflake.invalid";
          };

          stateDir = "/srv/buddy/${name}";
          defaultRepo = "/srv/buddy/${name}/work";
          servicePort = buddy.port;
          extraBinds = commonBinds ++ buddy.extraBinds;
        };

      launchers = lib.mapAttrs mkLauncher buddies;
    in
    {
      packages = launchers;

      # The buddybox argv check, instantiated per launcher. It pins the pty
      # bind, the read-only store, the session-socket masks, the rig on PATH,
      # the service port, the TERM fallback — and every extra bind above.
      checks = lib.mapAttrs' (
        name: launcher:
        lib.nameValuePair name (
          inputs.buddybox.lib.mkSandboxCheck {
            inherit pkgs launcher;
            agentPath = buddies.${name}.rig.entrypoint;
            name = "${name}-sandbox";
            extraBinds = commonBinds ++ buddies.${name}.extraBinds;
          }
        )
      ) launchers;
    };

  flake.nixosModules.ricebuddy = { pkgs, lib, ... }: {
    key = "sunflake:ricebuddy";

    # Tower and portable only.
    environment.systemPackages = lib.attrValues self.packages.${pkgs.stdenv.hostPlatform.system};
  };
}
