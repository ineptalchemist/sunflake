# buddy: the shared Unix account ricebuddy rigs run as.
#
# One account for every rig, not one per rig. What this adds is the wall
# between the agent and the human; rig-vs-rig separation stays a bwrap
# concern. The consequence is deliberate and worth repeating: two rigs on this
# UID can still signal each other and share /run/user/3000. See
# plan/sunflake-buddy-user.md.
#
# This module is only the host side — the account, the shared source tree, the
# polkit rule that lets you open a session as `buddy`, and the `buddy`
# launcher. The sandbox argv is ricebuddy's, unchanged.
{ ... }:
{
  flake.nixosModules.buddy =
    { pkgs, ... }:
    let
      # The one account, as on every host; see modules/hosts/*/configuration.nix.
      # A different installer name must be changed here too.
      human = "user";
      buddy = "buddy";
      uid = 3000;

      # The agent's working copy. World-readable on purpose: you rebuild from
      # it, and a readable tree costs nothing. It is a clone, never a checkout
      # you also commit to — .git is executable code as its owner.
      src = "/srv/buddy/src";

      launcher = pkgs.writeShellApplication {
        name = "buddy";
        runtimeInputs = [ pkgs.systemd ];
        text = ''
          if [ ! -d ${src}/sunflake/.git ]; then
            echo "buddy: no clone at ${src}/sunflake" >&2
            echo "  seed it once with:" >&2
            echo "    sudo cp -a \"\$HOME/Projects/sunflake\" ${src}/" >&2
            echo "    sudo chown -R ${buddy}:buddies ${src}/sunflake" >&2
            exit 1
          fi

          # A real logind session: clean environment, a PTY, /run/user/${toString uid}.
          # --setenv is the only way in, because machinectl deliberately inherits
          # nothing. SANDBOX_DISPLAY=0 is load-bearing: with display passthrough
          # ricebuddy binds this host's 0700 $XDG_RUNTIME_DIR, which buddy
          # cannot traverse.
          #
          # The service port is offset because --share-net is still on: the
          # human's own ricebuddy holds 50973.
          exec machinectl shell --uid=${buddy} \
            --setenv=SANDBOX_DISPLAY=0 \
            --setenv=SANDBOX_SERVICE_PORT=50974 \
            --setenv=SANDBOX_REPO=${src}/sunflake \
            .host /run/current-system/sw/bin/ricebuddy "$@"
        '';
      };
    in
    {
      key = "sunflake:buddy";

      users.groups.buddies = { };

      users.users.${buddy} = {
        inherit uid;
        isNormalUser = true;
        group = "buddies";
        home = "/home/buddy"; # homeMode defaults to 700

        # No password is set, so the account is locked. That is fine:
        # machinectl authenticates *you* (polkit) and only opens a session as
        # buddy; it never authenticates buddy. Do not add extraGroups here —
        # wheel, video, render or docker would each undo the separation.
      };

      # /srv itself is not created by NixOS. The source tree is created here,
      # then seeded once by hand (the launcher prints the commands).
      systemd.tmpfiles.rules = [
        "d /srv 0755 root root -"
        "d ${src} 0755 ${buddy} buddies -"
      ];

      # machinectl shell on .host asks for this action, not machine1.shell.
      security.polkit.enable = true;
      security.polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          if (action.id == "org.freedesktop.machine1.host-shell" &&
              subject.user == "${human}") {
            return polkit.Result.YES;
          }
        });
      '';

      environment.systemPackages = [ launcher ];
    };
}
