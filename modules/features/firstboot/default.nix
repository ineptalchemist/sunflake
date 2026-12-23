# First-boot account provisioning and home activation for the installer.
#
# `portable` uses sops-nix for account passwords; the installer uses this
# module for `tower-amd`, `tower-amd-plain` and `tower-nvidia`. Do not import
# this together with `self.nixosModules.sops`: both set `users.mutableUsers`,
# and they disagree.
#
# The installer cannot set the user's password before the first boot: NixOS
# creates the user database during first-boot activation, so a `chpasswd` from
# the installer is written before the account exists and is unreliable (the v1
# installer failed exactly this way). It also cannot bake the password into the
# built system, because the install copies a *pre-built* closure with
# `nixos-install --system` and the repository ships no credentials.
#
# So the installer writes a hashed entry to /var/lib/sunflake/initial-passwords
# and this oneshot applies it after activation (when `user` exists) and before
# the display manager, then removes the file. `users.mutableUsers` is already
# the NixOS default; it is set explicitly so the change survives later
# activations and nobody "fixes" it away.
#
# The installer also builds the base desktop standalone Home Manager generation
# (`user@<host>-desktop`) into the target store and leaves its path in
# /var/lib/sunflake/home-activation. NixOS knows nothing about standalone home
# profiles, so without this service the first login is bare Hyprland. The second
# oneshot activates that generation as `user` (which creates the home-manager
# profile and links the home files), before SDDM, and removes the marker. It
# needs no network or rebuild: the whole base desktop closure is already in the
# target store. The full app/agent profile stays for a later `rebuild home`.
#
# The home service is `requiredBy` display-manager: if activation fails, SDDM
# does not start and `user` does not silently land in a bare session. The
# marker stays, the error goes to the console and journal, and the activation
# log stays at /var/lib/sunflake/home-activation.log for diagnosis. Once the
# marker is gone the service is a no-op on later boots.
{ ... }: {
  flake.nixosModules.firstboot = { pkgs, config, ... }: {
    key = "sunflake:firstboot";

    systemd.tmpfiles.rules = [ "d /var/lib/sunflake 0700 root root -" ];

    systemd.services.sunflake-firstboot-passwords = {
      description = "Apply the installer-generated user password";
      wantedBy = [ "multi-user.target" ];
      before = [ "display-manager.service" ];
      unitConfig.ConditionPathExists = "/var/lib/sunflake/initial-passwords";

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${
          pkgs.writeShellApplication {
            name = "sunflake-firstboot-passwords";
            runtimeInputs = [
              pkgs.shadow
              pkgs.coreutils
            ];
            text = ''
              set -euo pipefail
              file=/var/lib/sunflake/initial-passwords
              chpasswd -e < "$file"
              rm -f "$file"
            '';
          }
        }/bin/sunflake-firstboot-passwords";
      };
    };

    systemd.services.sunflake-firstboot-home = {
      description = "Activate the installer-staged Home Manager generation";
      wantedBy = [ "multi-user.target" ];
      requiredBy = [ "display-manager.service" ];
      before = [ "display-manager.service" ];
      after = [
        "sunflake-firstboot-passwords.service"
        "nix-daemon.socket"
      ];
      wants = [ "nix-daemon.socket" ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        TimeoutStartSec = "15min";
        ExecStart = "${
          pkgs.writeShellApplication {
            name = "sunflake-firstboot-home";
            runtimeInputs = [
              config.nix.package
              pkgs.coreutils
              pkgs.util-linux
            ];
            text = ''
              set -euo pipefail
              marker=/var/lib/sunflake/home-activation
              log=/var/lib/sunflake/home-activation.log

              if [ ! -e "$marker" ]; then
                exit 0
              fi

              ( umask 077; : > "$log" )

              fail() {
                local msg
                msg="sunflake: first-boot home activation failed: $*"
                printf '%s\n' "$msg" >&2
                printf '%s\n' "$msg" >> "$log" || true
                printf '%s; see %s and journalctl -u sunflake-firstboot-home\n' "$msg" "$log" > /dev/console || true
                exit 1
              }

              if ! generation="$(cat "$marker")"; then
                fail "cannot read $marker"
              fi
              case "$generation" in
                /nix/store/*-home-manager-generation) ;;
                *) fail "invalid generation path in $marker: $generation" ;;
              esac
              if [ ! -x "$generation/activate" ]; then
                fail "no activate script in $generation"
              fi

              # The activation writes user-owned files and updates the profile.
              # It prints "user systemd daemon not running, skipping reload" when
              # no session exists yet; the user manager reads the linked units at
              # login, so no reload is needed on the first boot.
              if ! runuser -u user -- ${pkgs.coreutils}/bin/env \
                  HOME=/home/user \
                  USER=user \
                  LOGNAME=user \
                  PATH="$PATH" \
                  HOME_MANAGER_BACKUP_EXT=backup \
                  "$generation/activate" 2>&1 | tee -a "$log"; then
                fail "the staged generation could not be activated"
              fi

              rm -f "$marker"
            '';
          }
        }/bin/sunflake-firstboot-home";
      };
    };

    users.mutableUsers = true;
  };
}
