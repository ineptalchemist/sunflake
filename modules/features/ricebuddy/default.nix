# The three sandboxed buddies, each from its own rig repository.
#
# buddybox supplies the sandbox argv, the init stage and the argv check; each
# buddy repo supplies the rig (its instructions and tools); this module supplies
# the host context — state dir, port, bind map, the host agent's entrypoint.
# The buddy list, lanes and ports come from modules/_buddies.nix.
#
# The launchers are named `<buddy>-sandbox`: the human-facing `<buddy>` command
# is the `machinectl` wrapper in modules/features/buddy.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;

      registry = import ../../_buddies.nix;
      shared = registry.shared;

      # `bashInteractive` is what the harness spawns for its shell tool; its
      # `sh` is what the launcher binds to /bin/sh.
      tools = pkgs.buildEnv {
        name = "buddy-tools";
        paths = [ pkgs.bashInteractive ];
        pathsToLink = [ "/bin" ];
      };

      # The shared bind map every buddy gets. `inbox` is read-only; the rest
      # are writable.
      commonBinds = [
        {
          src = "${shared}/inbox";
          mode = "ro";
        }
      ]
      ++ map (lane: {
        src = "${shared}/${lane}";
        mode = "rw";
      }) (lib.remove "inbox" registry.lanes);

      # Each buddy's rig comes from the flake input of the same name; the
      # registry keeps the launcher names, ports, default repo and notes bind
      # in one place. `rootbuddy` is not here: it is not sandboxed.
      buddies = builtins.listToAttrs (
        map (
          buddy:
          lib.nameValuePair buddy.name {
            inherit (buddy) port;
            defaultRepo = "/srv/buddy/${buddy.name}/${buddy.defaultRepo or "work"}";
            rig = inputs.${buddy.name}.rigs.${system}."${buddy.name}-rig";
            extraBinds = [
              {
                src = "${shared}/${buddy.name}";
                mode = "rw";
              }
            ]
            ++ map (repo: {
              src = "/srv/buddy/${buddy.name}/${repo}";
              mode = "rw";
            }) (lib.remove (buddy.defaultRepo or "work") (buddy.repositories or [ ]))
            ++ lib.optional buddy.notes {
              src = "/srv/buddy/notes";
              mode = "rw";
            };
          }
        ) registry.buddies
      );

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

          # No `hostAgent`: buddybox's credential copy used to be pointed at the
          # host agent's entrypoint, but the launcher runs as `buddy` (through
          # `machinectl`), so it could never read the human's credentials — it
          # only ever printed a warning. The sandbox logs in itself, and the
          # shared outbox note asks buddybox to drop the copy outright.

          gitIdentity = {
            name = name;
            email = "${name}@sunflake.invalid";
          };

          stateDir = "/srv/buddy/${name}";
          defaultRepo = buddy.defaultRepo;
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
            inherit (buddies.${name}) port;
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
