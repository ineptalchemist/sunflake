# orcus: the dedicated host/orchestrator account (uid 3001).
#
# OpenCode runs here, unsandboxed, on its own uid: the host agent is not the
# human. The account gets what its work needs — the shared workspace
# (`buddies`), the system journal, KVM for VM tests — and nothing the human
# session has: no `wheel`, no password, no trusted-users entry, no keyring,
# no display session. The human reaches it through the `orcus` launcher (a
# `machinectl` wrapper, authenticated by the polkit rule in
# modules/features/buddy); inside the session `orcus-run` builds the
# environment and execs this repo's rig entrypoint.
#
# Deliberately absent this pass: no auto-started headless systemd user
# service. `linger = true` keeps the user manager around so one can be added
# later without touching the account.
{ self, inputs, ... }:
{
  flake.nixosModules.orcus =
    { pkgs, ... }:
    let
      home = "/agents/orcus";
      system = pkgs.stdenv.hostPlatform.system;
    in
    {
      key = "sunflake:orcus";

      users.groups.orcus.gid = 3001;

      users.users.orcus = {
        uid = 3001;
        isNormalUser = true;
        group = "orcus";
        # `buddies` for the shared workspace lanes and project checkouts,
        # `systemd-journal` for diagnostics, `kvm` for the installer's VM
        # tests. Nothing more: `wheel` here would be a second sudo path for
        # an account the human does not type a password into.
        extraGroups = [
          "buddies"
          "systemd-journal"
          "kvm"
        ];
        home = home;
        homeMode = "0700";
        # The legacy ricebuddy state tree already exists; tmpfiles below
        # creates only the two directories listed. Nothing is chowned
        # recursively — the old contents keep their owner until phase 2.
        createHome = false;
        linger = true;
        # No password and no wheel: the account is unreachable over ssh, and
        # `machinectl` authenticates the caller (the human), not the target.
      };

      systemd.tmpfiles.rules = [
        "d ${home} 0700 orcus orcus -"
        "d ${home}/ricebuddy 0700 orcus orcus -"
      ];

      environment.systemPackages = [
        self.packages.${system}.orcus
        self.packages.${system}.orcus-run
      ];
    };

  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;
    in
    {
      # The human-facing launcher: the same shape as the `buddy` wrapper in
      # modules/features/buddy, so `TERM` is the only thing inherited —
      # machinectl gives the session a clean environment. The polkit
      # AUTH_ADMIN rule for org.freedesktop.machine1.host-shell already
      # lives in modules/features/buddy; a second rule here would be a
      # duplicate decision, not a second door.
      packages.orcus = pkgs.writeShellApplication {
        name = "orcus";
        runtimeInputs = [ pkgs.systemd ];
        text = ''
          exec machinectl shell --uid=orcus \
            --setenv=TERM="''${TERM:-xterm-256color}" \
            .host /run/current-system/sw/bin/orcus-run "$@"
        '';
        meta.description = "Open a shell/agent session as the orcus host account";
      };

      # Runs inside the orcus session, launched by `orcus` above. The
      # environment is self-contained on purpose: orcus's own HOME and XDG
      # dirs, never a pointer into /agents/shared (that tree is group
      # infrastructure, not a config home, and pointing a personal
      # XDG_CONFIG_HOME at it would scatter state into a shared tree). cwd
      # is the sunflake checkout, where the rig's rules apply.
      packages.orcus-run = pkgs.writeShellApplication {
        name = "orcus-run";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          if [ "$(id -un)" != "orcus" ]; then
            printf 'orcus-run: run it inside an orcus session (the "orcus" launcher opens one)\n' >&2
            exit 1
          fi

          export HOME=/agents/orcus
          export USER=orcus LOGNAME=orcus
          export XDG_CONFIG_HOME=/agents/orcus/.config
          export XDG_DATA_HOME=/agents/orcus/.local/share
          export XDG_STATE_HOME=/agents/orcus/.local/state
          export XDG_CACHE_HOME=/agents/orcus/.cache
          mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME" "$XDG_CACHE_HOME"

          cd /agents/projects/sunflake

          exec ${self.rigs.${system}.sunflake-rig.entrypoint}/bin/opencode "$@"
        '';
        meta.description = "Launch the sunflake host agent inside an orcus session";
      };

      # The orcus invariants, read from every desktop host's *evaluated*
      # configuration (same shape as modules/checks/drift): one host that
      # drifts alone fails here. `server` is bare by design and has no
      # orcus module; the package greps pin what the two launchers do.
      checks.orcus =
        let
          hosts = lib.subtractLists [ "server" ] (builtins.attrNames self.nixosConfigurations);

          configOf = host: self.nixosConfigurations.${host}.config;
          userOf = host: (configOf host).users.users.orcus or null;
          gidOf = host: (configOf host).users.groups.orcus.gid or null;
          trustedOf = host: (configOf host).nix.settings.trusted-users or [ ];
          rulesOf = host: (configOf host).systemd.tmpfiles.rules or [ ];

          wantGroups = [
            "buddies"
            "kvm"
            "systemd-journal"
          ];
          wantRules = [
            "d /agents/orcus 0700 orcus orcus -"
            "d /agents/orcus/ricebuddy 0700 orcus orcus -"
          ];
          # The buddy module's phase-2 placeholder, before orcus owned the
          # directory: must not come back.
          oldPlaceholder = "d /agents/orcus 0755 root root -";

          sorted = list: lib.concatStringsSep " " (lib.sort (a: b: a < b) list);

          # One assertion: a shell `problem` line, or nothing.
          say =
            host: what: got: want:
            if got == want then
              ""
            else
              ''problem "${host}: ${what}: got ${toString got}, want ${toString want}"'';

          hostAssertions =
            host:
            let
              u = userOf host;
              rules = rulesOf host;
            in
            if u == null then
              [ ''problem "${host}: no orcus user declared"'' ]
            else
              [
                (say host "uid" (u.uid or 0) 3001)
                (say host "primary group" (u.group or "") "orcus")
                (say host "groups.orcus.gid" (gidOf host) 3001)
                (say host "extraGroups" (sorted (u.extraGroups or [ ])) (sorted wantGroups))
                (say host "home" (u.home or "") "/agents/orcus")
                (say host "homeMode" (u.homeMode or "") "0700")
                (say host "linger" (u.linger or false) true)
              ]
              ++ map (
                rule: if lib.elem rule rules then "" else ''problem "${host}: tmpfiles rule missing: ${rule}"''
              ) wantRules
              ++ lib.optionals (lib.elem oldPlaceholder rules) [
                ''problem "${host}: the old buddy orcus placeholder tmpfiles rule is present"''
              ]
              ++ lib.optionals (lib.elem "orcus" (trustedOf host)) [
                ''problem "${host}: orcus is in nix.settings.trusted-users"''
              ];
        in
        pkgs.runCommand "sunflake-orcus-check" { } ''
          set -eu
          fail=0
          problem() { echo "error: $*" >&2; fail=1; }

          ${lib.concatStringsSep "\n" (lib.concatMap hostAssertions hosts)}

          # The launcher opens a machinectl session as orcus; neither script
          # escalates.
          if ! grep -q -- "--uid=orcus" ${self.packages.${system}.orcus}/bin/orcus; then
            problem "orcus launcher: no --uid=orcus"
          fi
          if grep -qE '\bsudo\b' ${self.packages.${system}.orcus}/bin/orcus; then
            problem "orcus launcher: uses sudo"
          fi
          if ! grep -q "id -un" ${self.packages.${system}.orcus-run}/bin/orcus-run; then
            problem "orcus-run: no id -un guard"
          fi
          if ! grep -q "XDG_CONFIG_HOME=/agents/orcus" ${
            self.packages.${system}.orcus-run
          }/bin/orcus-run; then
            problem "orcus-run: XDG_CONFIG_HOME is not orcus's own home"
          fi
          if ! grep -q "/bin/opencode" ${self.packages.${system}.orcus-run}/bin/orcus-run; then
            problem "orcus-run: does not exec the rig entrypoint"
          fi
          if grep -qE '\bsudo\b' ${self.packages.${system}.orcus-run}/bin/orcus-run; then
            problem "orcus-run: uses sudo"
          fi

          if [ "$fail" -ne 0 ]; then
            echo "orcus invariants failed (modules/features/orcus); fix the host or module." >&2
            exit 1
          fi
          touch $out
        '';
    };
}
