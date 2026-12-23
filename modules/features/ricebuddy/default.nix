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

      # OpenCode 2's persistent-terminal helper is an embedded generic glibc
      # ELF whose interpreter is /lib64/ld-linux-x86-64.so.2. NixOS has no
      # such loader and the sandbox does not bind /lib64, so the helper cannot
      # exec and every terminal pane fails with a 503. Bind the Nix loader at
      # that path; its own RUNPATH finds the matching glibc.
      loaderBind = {
        src = pkgs.stdenv.cc.bintools.dynamicLinker;
        dest = "/lib64/ld-linux-x86-64.so.2";
        mode = "ro";
      };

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
      # in one place. `rootbuddy` has its own user-space module, not a sandbox
      # launcher.
      # One domain per buddy, not a hand-picked list: every checkout under
      # projects/ is visible read-only (so an agent can inspect another's work
      # without being able to damage it), and the buddy's own projects are
      # bound read-write on top. `defaultRepo` is a project name under
      # projects/ and becomes the sandbox cwd.
      names = map (buddy: buddy.name) registry.buddies;
      buddies = builtins.listToAttrs (
        map (
          buddy:
          lib.nameValuePair buddy.name {
            inherit (buddy) port;
            defaultRepo = "${registry.root}/projects/${buddy.defaultRepo}";
            rig = inputs.${buddy.name}.rigs.${system}."${buddy.name}-rig";
            extraBinds = [
              {
                src = "${shared}/${buddy.name}";
                mode = "rw";
              }
              # Every checkout, read-only; the buddy's own projects below are
              # bound read-write over it.
              {
                src = "${registry.root}/projects";
                mode = "ro";
              }
            ]
            # The buddy's own checkouts, read-write.
            ++ map (project: {
              src = "${registry.root}/projects/${project}";
              mode = "rw";
            }) buddy.projects
            ++ lib.optional (buddy.notes or false) {
              src = "${registry.root}/notes";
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

          # buddybox has no host credential copy: the sandbox logs in itself
          # (`opencode auth login`) and the credentials persist in its own home.
          # Nothing here points at the host agent's entrypoint.

          gitIdentity = {
            name = name;
            email = "${name}@sunflake.invalid";
          };

          stateDir = "${registry.root}/buddies/${name}";
          defaultRepo = buddy.defaultRepo;
          servicePort = buddy.port;
          extraBinds = commonBinds ++ buddy.extraBinds ++ [ loaderBind ];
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
            extraBinds = commonBinds ++ buddies.${name}.extraBinds ++ [ loaderBind ];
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
