# The install medium: a minimal NixOS ISO that carries this repository and the
# five private flake inputs, so a fresh machine needs no GitHub credentials and
# no second stick.
#
#   nix build .#installerIso
#   sudo dd if=result/iso/*.iso of=/dev/sdX bs=4M status=progress conv=fsync
#
# The ISO lands its payload at /iso/sunflake (this tree) and /iso/repos/<name>
# (buddybox and the four rigs). The runbook is docs/install.md; see it for the
# pre-flight checks and the exact nixos-install command.
#
# Build from a clean tree: `self.outPath` is the *tracked* tree, so an untracked
# file is silently missing from /iso/sunflake. `git add -A` (or commit) first.
#
# Deliberately no `system.build.toplevel` of a host in `isoImage.storeContents`:
# the stick carries sources, not the 7 GB target closure. `nixos-install` builds
# with `--store /mnt`, so the system closure is substituted onto the target disk;
# the install needs network (cache.nixos.org) but not much RAM.
{ self, inputs, ... }:
let
  system = "x86_64-linux";
  inherit (inputs.nixpkgs) lib;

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
in
{
  flake.nixosConfigurations.installer = lib.nixosSystem {
    inherit system;

    modules = [
      (inputs.nixpkgs.outPath + "/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix")

      ({ pkgs, ... }: {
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
          pkgs.vim
          pkgs.nano
        ];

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

  perSystem = { system, ... }: {
    packages.installerIso = self.nixosConfigurations.installer.config.system.build.isoImage;
  };
}
