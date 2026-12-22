# Cross-host invariants: the hosts are one system with per-host deltas, and a
# delta nobody decided on is drift.
#
# Each host is its own nixosSystem, so a rule in one host's file does not reach
# the others. That is how vault stayed an initrd unlock device (a second
# passphrase at boot) on portable and tower-nvidia after tower-amd fixed it.
# This check reads every host's *actual* evaluated config and fails the build
# when one of the facts below changes on one host only.
#
# Two classes of host, because `server` is deliberately a bare install
# (headless, no display, no home desktop):
#
#   desktop   portable, tower-amd, tower-nvidia
#   bare      server
#
# The exceptions are listed explicitly below. A failure means either the drift
# is a bug, or a new exception is intended -- then add it here with a comment
# saying why.
#
# What it cannot see: drift between the declaration and what a machine has
# actually switched (a `rebuild home` not run). That needs the running host.

# KNOWN DRIFT at the time this check was written (it fails until these are
# fixed): portable and tower-nvidia still unlock vault in stage 1 and mount
# /data at boot; only tower-amd carries the fix. The vault's stage-2 entry is
# checked too: without it `systemd-cryptsetup@vault.service` has no unit after
# switch-root, and the documented on-demand unlock command does nothing.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;

      hosts = builtins.attrNames self.nixosConfigurations;

      # Headless by design: it skips the desktop rules.
      bareHosts = [ "server" ];
      desktopHosts = lib.subtractLists bareHosts hosts;

      configOf = host: self.nixosConfigurations.${host}.config;
      userOf = host: (configOf host).users.users.user or { };
      luksOf = host: (configOf host).boot.initrd.luks.devices or { };
      # The vault's stage-2 crypttab lines (comments ignored): what
      # systemd-cryptsetup@vault.service is generated from after switch-root.
      vaultCrypttabOf =
        host:
        let
          text = (configOf host).environment.etc."crypttab".text or "";
          lines = lib.filter (l: l != "" && !(lib.hasPrefix "#" l)) (lib.splitString "\n" text);
          fields = l: lib.filter (f: f != "") (lib.splitString " " l);
        in
        lib.filter (l: (fields l) != [ ] && builtins.head (fields l) == "vault") lines;
      opensshOf = host: (configOf host).services.openssh;

      # The workstation key, committed on purpose in every host that takes ssh
      # (public keys are not secrets). Compared by type + prefix, not the whole
      # key: a rotation should be one failure, not four.
      workstationKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5";
      hasWorkstationKey =
        host: lib.any (k: lib.hasPrefix workstationKey k) (userOf host).openssh.authorizedKeys.keys or [ ];

      # --- Desktop invariants
      desktopUid = 1001;
      desktopGroups = [
        "buddies"
        "wheel"
        "networkmanager"
        "video"
        "render"
        "input"
      ];

      sorted = list: lib.concatStringsSep " " (lib.sort (a: b: a < b) list);

      homeNames = builtins.attrNames self.homeConfigurations;
      homeMissing = host: !(builtins.elem "user@${host}" homeNames);
    in
    {
      checks.drift = pkgs.runCommand "sunflake-drift-check" { } ''
        set -eu
        fail=0
        problem() { echo "error: $*" >&2; fail=1; }

        ${lib.concatMapStringsSep "\n" (host: ''
          # ${host}: the desktop account is the same everywhere.
          uid="${toString (userOf host).uid}"
          if [ "$uid" != "${toString desktopUid}" ]; then
            problem "${host}: user uid is $uid, expected ${toString desktopUid}"
          fi
          groups="${sorted ((userOf host).extraGroups or [ ])}"
          want="${sorted desktopGroups}"
          if [ "$groups" != "$want" ]; then
            problem "${host}: user groups are [$groups], expected [$want]"
          fi
        '') desktopHosts}

        ${lib.concatMapStringsSep "\n" (host: ''
          # ${host}: vault carries only /data. Unlocking it in stage 1 buys
          # nothing and costs a second prompt racing on one console. Unlock it
          # on demand:
          #   sudo systemctl start systemd-cryptsetup@vault.service && sudo mount /data
          if [[ " ${lib.concatStringsSep " " (builtins.attrNames (luksOf host))} " == *" vault "* ]]; then
            opts="${lib.concatStringsSep " " (luksOf host).vault.crypttabExtraOpts or [ ]}"
            if [[ " $opts " != *" noauto "* ]]; then
              problem "${host}: vault is unlocked in stage 1 (crypttab opts: [$opts])"
            fi
          fi
          ${lib.optionalString ((configOf host).fileSystems ? "/data") ''
            dataOpts=" ${lib.concatStringsSep " " ((configOf host).fileSystems."/data".options or [ ])} "
            if [[ "$dataOpts" != *" noauto "* ]]; then
              problem "${host}: /data is mounted at boot without noauto -- it pulls the vault in"
            fi
          ''}
          ${lib.optionalString (luksOf host ? vault) ''
            # ${host}: the vault also needs a stage-2 crypttab entry, or the
            # documented on-demand unlock has no unit to start after switch-root.
          ''}
          ${
            if !(luksOf host ? vault) then
              ""
            else if vaultCrypttabOf host == [ ] then
              ''problem "${host}: no stage-2 /etc/crypttab entry for vault -- systemctl start systemd-cryptsetup@vault.service would have no unit (sunflake modules/system/storage)"''
            else if lib.any (l: !(lib.hasInfix "noauto" l)) (vaultCrypttabOf host) then
              ''problem "${host}: the stage-2 crypttab entry for vault is not noauto -- boot would unlock it"''
            else
              ""
          }
        '') hosts}

        ${lib.concatMapStringsSep "\n" (host: ''
          # ${host}: remote logins are key-only and carry the workstation key.
          ${
            if (opensshOf host).enable then
              ''
                ${lib.optionalString (((opensshOf host).settings.PasswordAuthentication or true) != false) ''
                  problem "${host}: sshd allows password authentication"
                ''}
                ${lib.optionalString (((opensshOf host).settings.KbdInteractiveAuthentication or true) != false) ''
                  problem "${host}: sshd allows keyboard-interactive authentication (a second password route)"
                ''}
                ${
                  if hasWorkstationKey host then
                    ""
                  else
                    ''
                      problem "${host}: the workstation ssh key is not authorized for user"
                    ''
                }
              ''
            else
              ""
          }
        '') hosts}

        ${lib.concatMapStringsSep "\n" (host: ''
          # ${host}: a host has a matching home configuration. Evaluated here
          # (not in the script: the sandbox has no nix, no network and no repo).
          ${
            if homeMissing host then
              ''
                problem "${host}: no homeConfigurations.\"user@${host}\" -- the host has no home config"
              ''
            else
              ""
          }
        '') hosts}

        if [ "$fail" -ne 0 ]; then
          echo "These are cross-host invariants (modules/checks/drift): fix the host, or add a documented exception there." >&2
          exit 1
        fi
        touch $out
      '';
    };
}
