# buddy: the shared Unix account the three sandboxed rigs run as.
#
# One account, three rigs. What this adds is the wall between the agents and
# the human; rig-vs-rig separation stays a bwrap concern. The consequence is
# deliberate: two rigs on this UID can still signal each other and share
# /run/user/3000.
#
# This module is the host side: the account, the shared workspace, the polkit
# rule that lets you open a session as `buddy`, and the three launchers. The
# buddy list, lanes and ports come from modules/_buddies.nix.
{ ... }:
{
  flake.nixosModules.buddy =
    { pkgs, lib, ... }:
    let
      human = "user";
      buddy = "buddy";
      uid = 3000;

      registry = import ../../_buddies.nix;
      shared = registry.shared;
      names = map (b: b.name) registry.buddies;

      # Each buddy has one checkout, except ricebuddy's sunflake/ricebuddy pair.
      repoPaths = lib.concatMap (
        buddy:
        let
          base = "/srv/buddy/${buddy.name}";
        in
        if (buddy.repositories or [ ]) == [ ] then
          [ "${base}/work" ]
        else
          [ "${base}/repositories" ] ++ map (repo: "${base}/${repo}") buddy.repositories
      ) registry.buddies;

      # The human-facing launchers. Each opens a logind session as `buddy` and
      # execs the inner sandbox launcher built by modules/features/ricebuddy.
      launcher =
        name:
        pkgs.writeShellApplication {
          inherit name;
          runtimeInputs = [ pkgs.systemd ];
          text = ''
            # A real logind session: clean environment, a PTY, /run/user/${toString uid}.
            # --setenv is the only way in, because machinectl inherits nothing.
            # SANDBOX_DISPLAY=0 is load-bearing: the buddy cannot traverse the
            # human's 0700 $XDG_RUNTIME_DIR.
            exec machinectl shell --uid=${buddy} \
              --setenv=SANDBOX_DISPLAY=0 \
              .host /run/current-system/sw/bin/${name}-sandbox "$@"
          '';
        };

      # Every writable directory gets the same default group ACL, so files the
      # human or a buddy creates stay group-writable despite umask 022. The
      # inbox is the exception: the human writes, the agents read.
      writable = [
        "/srv/buddy/notes"
      ]
      ++ map (lane: "${shared}/${lane}") (lib.remove "inbox" registry.lanes)
      ++ map (name: "${shared}/${name}") names
      ++ repoPaths;

      # The shared `tmp` lane is for ephemeral hand-offs; everything else keeps
      # the usual no-age rule.
      laneAge = lane: if lane == "tmp" then "30d" else "-";

      dirs = [
        "d /srv 0755 root root -"
        "d /srv/buddy 0755 root root -"
        "d ${shared} 2755 root buddies -"
        "d ${shared}/inbox 2755 user buddies -"
      ]
      ++ map (lane: "d ${shared}/${lane} 2775 buddy buddies ${laneAge lane}") (
        lib.remove "inbox" registry.lanes
      )
      ++ [ "d /srv/buddy/notes 2775 buddy buddies -" ]
      ++ lib.concatMap (
        buddy:
        let
          base = "/srv/buddy/${buddy.name}";
        in
        [
          "d ${shared}/${buddy.name} 2775 buddy buddies -"
          "d ${base} 0750 buddy buddies -"
          "d ${base}/home 0700 buddy buddies -"
        ]
        ++ (
          if (buddy.repositories or [ ]) == [ ] then
            [ "d ${base}/work 0750 buddy buddies -" ]
          else
            [ "d ${base}/repositories 2770 buddy buddies -" ]
            ++ map (repo: "d ${base}/${repo} 2770 buddy buddies -") buddy.repositories
        )
      ) registry.buddies;

      acls = map (path: "a ${path} - - - - g:buddies:rwx,d:g:buddies:rwx") writable ++ [
        "a ${shared}/inbox - - - - g:buddies:r-x,d:g:buddies:r-x"
      ];
    in
    {
      key = "sunflake:buddy";

      users.groups.buddies = { };

      users.users.${buddy} = {
        inherit uid;
        isNormalUser = true;
        group = "buddies";
        home = "/home/buddy"; # homeMode defaults to 700

        # No password: the account is locked. machinectl authenticates *you*
        # (polkit) and only opens a session as buddy. Do not add extraGroups
        # here — wheel, video, render or docker would each undo the separation.
      };

      # The human joins the shared group for read-back and the shared space.
      users.users.${human}.extraGroups = [ "buddies" ];

      systemd.tmpfiles.rules =
        dirs
        ++ acls
        ++ [
          # The human-facing note; the agents bind the subdirectories, not this
          # file, so the rule that matters to them lives in the riglets.
          "f ${shared}/README.md 0644 root root - Shared agent workspace: no secrets; use the inbox/outbox lanes."
        ];

      # machinectl shell on .host asks for this action, not machine1.shell.
      # The action exposes no target-UID detail, so a blanket YES would also
      # allow `machinectl shell --uid=root`. Require the admin password on
      # every host shell instead of caching an authorization.
      security.polkit.enable = true;
      security.polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          if (action.id == "org.freedesktop.machine1.host-shell" &&
              subject.user == "${human}") {
            return polkit.Result.AUTH_ADMIN;
          }
        });
      '';

      environment.systemPackages = map launcher names;
    };
}
