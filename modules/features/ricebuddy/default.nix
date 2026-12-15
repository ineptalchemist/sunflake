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
      # One domain per buddy, not a hand-picked list: the whole state tree is
      # bound read-write (home/ is the sandbox $HOME anyway), and every other
      # buddy's tree read-only, so an agent can inspect another's work without
      # being able to damage it. The defaultRepo is a repo name under
      # repositories/ and becomes the sandbox cwd.
      names = map (buddy: buddy.name) registry.buddies;
      buddies = builtins.listToAttrs (
        map (
          buddy:
          lib.nameValuePair buddy.name {
            inherit (buddy) port;
            defaultRepo = "/srv/buddy/${buddy.name}/repositories/${buddy.defaultRepo}";
            rig = inputs.${buddy.name}.rigs.${system}."${buddy.name}-rig";
            extraBinds = [
              {
                src = "${shared}/${buddy.name}";
                mode = "rw";
              }
              # The whole domain read-write: every checkout under repositories/
              # is this buddy's to edit, with no per-repo list to maintain.
              {
                src = "/srv/buddy/${buddy.name}";
                mode = "rw";
              }
            ]
            # Other buddies' checkouts, read-only. Their `home/` is left out on
            # purpose: it holds that sandbox's credentials.
            ++ map (other: {
              src = "/srv/buddy/${other}/repositories";
              mode = "ro";
            }) (lib.remove buddy.name names)
            ++ lib.optional (buddy.notes or false) {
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

          # buddybox has no host credential copy: the sandbox logs in itself
          # (`opencode auth login`) and the credentials persist in its own home.
          # Nothing here points at the host agent's entrypoint.

          gitIdentity = {
            name = name;
            email = "${name}@sunflake.invalid";
          };

          stateDir = "/srv/buddy/${name}";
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
