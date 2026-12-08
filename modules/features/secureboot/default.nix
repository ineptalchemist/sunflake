# Secure Boot via Lanzaboote, plus the one-time TPM2 enrollment command.
#
# Lanzaboote replaces the systemd-boot module: it installs a signed systemd-boot
# and one signed UKI per generation. `autoGenerateKeys` lets the *first* boot
# create the keys (the first install is allowed to be unsigned), and
# `autoEnrollKeys` stages the EFI authenticated variables so systemd-boot
# enrolls them on the next boot. That is why the installer can hand off with
# Secure Boot still in setup mode.
#
# The firmware must be in setup mode for enrollment to succeed, and a BIOS
# supervisor password is required for any of this to mean anything: without it
# the next person can simply disable Secure Boot.
{ inputs, lib, ... }: {
  flake.nixosModules.secureboot = { pkgs, ... }: {
    key = "sunflake:secureboot";

    imports = [ inputs.lanzaboote.nixosModules.lanzaboote ];

    # Lanzaboote replaces systemd-boot; the shared boot module still enables it
    # for the towers/server, so force it off here rather than editing that module.
    boot.loader.systemd-boot.enable = lib.mkForce false;

    boot.lanzaboote = {
      enable = true;
      pkiBundle = "/var/lib/sbctl";

      # The ESP is 1 GiB. Lanzaboote's stub keeps the kernel and initrd separate
      # from the small UKI, so five generations leave comfortable headroom.
      configurationLimit = 5;

      autoGenerateKeys.enable = true;

      autoEnrollKeys = {
        enable = true;
        autoReboot = true; # complete enrollment without another prompt
        includeMicrosoftKeys = true; # Option ROMs
        includeFirmwareBuiltinKeys = true; # LG firmware updates
      };
    };

    environment.systemPackages = [
      pkgs.sbctl
      (pkgs.writeShellApplication {
        name = "sunflake-secureboot";
        runtimeInputs = [
          pkgs.systemd
          pkgs.sbctl
          pkgs.cryptsetup
          pkgs.gnugrep
          pkgs.coreutils
        ];
        text = builtins.readFile ./sunflake-secureboot.sh;
        meta.description = "Enroll the LUKS volumes in the TPM2 at PCR 7";
      })
    ];
  };
}
