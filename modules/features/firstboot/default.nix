# First-boot account provisioning for the installer.
#
# `portable` uses sops-nix for account passwords; the installer uses this
# service for `tower-amd` and `tower-nvidia`. Do not import this together with
# `self.nixosModules.sops`: both set `users.mutableUsers`, and they disagree.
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
{ ... }: {
  flake.nixosModules.firstboot = { pkgs, ... }: {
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

    users.mutableUsers = true;
  };
}
