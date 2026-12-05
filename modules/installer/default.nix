# The install medium: a minimal NixOS live ISO carrying this repository and the
# five private flake inputs. It deliberately does *not* carry a pre-built
# system: the install is a normal `nixos-install --flake`, built from the
# sources on the stick, with the network supplying the public packages.
#
#   nix build .#installerIso
#   sudo dd if=result/iso/*.iso of=/dev/sdX bs=4M status=progress conv=fsync
#
# The payload lands at /iso/sunflake (this tree) and /iso/repos/<name>. The
# runbook is docs/install.md.
#
# Build from a clean tree: `self.outPath` is the *tracked* tree, so an untracked
# file is silently missing from /iso/sunflake. `git add -A` (or commit) first.
{ self, inputs, ... }:
let
  system = "x86_64-linux";
  inherit (inputs.nixpkgs) lib;
  pkgs = inputs.nixpkgs.legacyPackages.${system};

  sunflakeInstall = pkgs.writeShellApplication {
    name = "sunflake-install";
    runtimeInputs = with pkgs; [
      curl
      gawk
      git
      gnugrep
      util-linux
      networkmanager
      inputs.disko.packages.${system}.disko
    ];
    text = builtins.readFile ./sunflake-install.sh;
  };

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
          sunflakeInstall
          pkgs.vim
          pkgs.nano
        ];

        # A root shell on the console: the runbook's commands run as root.
        services.getty.autologinUser = lib.mkForce "root";

        # Autostart the installer on tty1; tty2+ stay normal root shells.
        system.activationScripts.sunflakeInstaller = ''
          install -d -m 700 /root
          cat > /root/.bash_profile <<'PROFILE'
          if [ "$(tty)" = "/dev/tty1" ] && [ ! -e /run/sunflake/done ]; then
            /run/current-system/sw/bin/sunflake-install || echo "sunflake-install exited; run 'sunflake-install' to retry."
          fi
          PROFILE
        '';

        isoImage.volumeID = "sunflake-installer";

        # The payload: this repo at the built commit, and the locked input
        # sources from flake.lock. Targets are ISO-root paths; the live system
        # mounts this volume at /iso, so the runbook uses /iso/sunflake.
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

  # Top-level rather than `packages.installerIso`: the build command stays
  # `nix build .#installerIso` and the ISO is not part of the host package set.
  flake.installerIso = self.nixosConfigurations.installer.config.system.build.isoImage;
}
