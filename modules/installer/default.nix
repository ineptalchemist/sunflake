# The install medium: a minimal NixOS ISO that carries this repository, the five
# private flake inputs, the *complete* `portable` system closure, and the
# pre-built home generation. The install is therefore offline: `nixos-install`
# is given the pre-built system path (`--system`) instead of evaluating the
# flake on the target.
#
#   nix build .#installerIso
#   sudo dd if=result/iso/*.iso of=/dev/sdX bs=4M status=progress conv=fsync
#
# The ISO lands its payload at /iso/sunflake (this tree) and /iso/repos/<name>
# (buddybox and the four rigs). The runbook is docs/install.md; the automatic
# path is the `sunflake-install` service on tty1.
#
# Build from a clean tree: `self.outPath` is the *tracked* tree, so an untracked
# file is silently missing from /iso/sunflake. `git add -A` (or commit) first.
{ self, inputs, ... }:
let
  system = "x86_64-linux";
  inherit (inputs.nixpkgs) lib;
  pkgs = inputs.nixpkgs.legacyPackages.${system};

  # The payload the installer writes to the target. Both are built into the
  # ISO's store, so the install needs no network at all.
  portableSystem = self.nixosConfigurations.portable.config.system.build.toplevel;
  portableHome = self.homeConfigurations."user@portable".activationPackage;

  # The private inputs. Their locked sources are copied to /repos/<name>; the
  # runbook overrides them by path, which is what avoids a token on the
  # installer. Keep this in sync with the flake inputs.
  privateInputs = [
    "buddybox"
    "ricebuddy"
    "codebuddy"
    "notebuddy"
    "rootbuddy"
  ];

  # The installer itself. SUNFLAKE_SYSTEM/SUNFLAKE_HOME are baked in; the script
  # does no flake evaluation.
  sunflakeInstall = pkgs.writeShellApplication {
    name = "sunflake-install";
    runtimeInputs = [
      inputs.disko.packages.${system}.disko
      pkgs.nixos-install
      pkgs.nix
      pkgs.openssl
      pkgs.xkcdpass
      pkgs.sbctl
      pkgs.cryptsetup
      pkgs.util-linux
      pkgs.coreutils
      pkgs.findutils
      pkgs.gnugrep
      pkgs.gnused
      pkgs.systemd
      pkgs.bash
    ];
    text = builtins.readFile ./sunflake-install.sh;
    meta.description = "Install sunflake offline from the installer ISO";
  };
in
{
  flake.nixosConfigurations.installer = lib.nixosSystem {
    inherit system;

    modules = [
      (inputs.nixpkgs.outPath + "/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix")

      ({ config, pkgs, ... }: {
        # The minimal CD does not enable flakes globally. `nixos-install
        # --flake` passes the flags itself, but `nix eval` / `nix build` on
        # the live system need them.
        nix.settings.experimental-features = [
          "nix-command"
          "flakes"
        ];

        # disko is the only extra tool the runbook needs. Do *not* import
        # `disko.nixosModules.disko`: it would take over the live ISO's
        # fileSystems and LUKS definitions. `vim`/`nano` are escape hatches if
        # the pre-flight hardware check turns something up on the day.
        environment.systemPackages = [
          inputs.disko.packages.${system}.disko
          sunflakeInstall
          pkgs.sbctl
          pkgs.vim
          pkgs.nano
        ];

        # The target closure and the home generation, in the ISO's store. The
        # live system's `register-nix-paths` unit loads their registration, so
        # `nixos-install --system` can copy them to /mnt without a network.
        isoImage.storeContents = [
          config.system.build.toplevel
          portableSystem
          portableHome
        ];

        # Autostart the installer on tty1. tty2+ stay as root shells (the
        # profile guard only fires on tty1) so a failed install is recoverable.
        services.getty.autologinUser = lib.mkForce "root";
        system.activationScripts.sunflakeInstaller = ''
          install -d -m 700 /root
          cat > /root/.bash_profile <<'PROFILE'
          if [ "$(tty)" = "/dev/tty1" ] && [ -d /iso/sunflake ] && [ ! -e /run/sunflake/started ]; then
            exec /run/current-system/sw/bin/sunflake-install
          fi
          PROFILE
        '';

        isoImage.volumeID = "sunflake-installer";

        # The payload. /sunflake is this repo at the built commit; the
        # /repos entries are the locked input sources from flake.lock.
        isoImage.contents = [
          {
            source = self.outPath;
            target = "/sunflake";
          }
        ]
        ++ map (name: {
          source = inputs.${name}.outPath;
          target = "/repos/${name}";
        }) privateInputs;
      })
    ];
  };

  # A top-level output rather than `packages.installerIso`: `portable` itself
  # references `self.packages.rebuild`, and putting the ISO under `packages`
  # makes that evaluation force the installer, which references `portable` —
  # an infinite recursion. A top-level attribute is still `nix build .#installerIso`.
  flake.installerIso = self.nixosConfigurations.installer.config.system.build.isoImage;
}
