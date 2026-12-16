# The install medium: a minimal NixOS live ISO carrying this repository and the
# five flake inputs, plus `sunflake-install` — a terminal UI over the
# steps in docs/install.md. It does *not* carry a pre-built system: the install
# is a normal `nixos-install --flake`, built from the sources on the stick, so
# it needs a network. The design is plan/sunflake-installer-v3-plan.md.
#
#   nix build .#installerIso
#   sudo dd if=result/iso/*.iso of=/dev/sdX bs=4M status=progress conv=fsync
#
# The payload lands at /iso/sunflake (this tree) and /iso/repos/<name>.
#
# Build from a clean tree: `self.outPath` is the *tracked* tree, so an untracked
# file is silently missing from /iso/sunflake. `git add -A` (or commit) first.
{ self, inputs, ... }:
let
  system = "x86_64-linux";
  inherit (inputs.nixpkgs) lib;
  pkgs = inputs.nixpkgs.legacyPackages.${system};

  # The five flake inputs. Their locked sources are copied to /repos/<name>;
  # the installer overrides them by path, which is what avoids a token on the
  # installer. Keep this in sync with the flake inputs.
  privateInputs = [
    "buddybox"
    "ricebuddy"
    "codebuddy"
    "notebuddy"
    "rootbuddy"
  ];

  # What the installer may install. Paths are relative to the flake root on the
  # ISO (/iso/sunflake). `luksDevices` must name the `name` of every LUKS
  # device in the host's _disko.nix — modules/checks/installer asserts it.
  #
  # `passwords` is how the accounts get a password. `firstboot`: the installer
  # writes hashes and self.nixosModules.firstboot applies them after the
  # accounts exist. There is deliberately no host here that uses sops yet: that
  # needs the host age key restored before the wipe, which is not built.
  installerHosts = {
    tower-amd = {
      diskoConfig = "modules/hosts/tower-amd/_disko.nix";
      hardwareConfig = "modules/hosts/tower-amd/_hardware-configuration.nix";
      # The committed file is a placeholder: regenerate it on the machine.
      generateHardwareConfig = true;
      luksDevices = [
        "cryptroot"
        "vault"
      ];
      passwords = "firstboot";
    };
    tower-nvidia = {
      diskoConfig = "modules/hosts/tower-nvidia/_disko.nix";
      hardwareConfig = "modules/hosts/tower-nvidia/_hardware-configuration.nix";
      # The committed file is a placeholder: regenerate it on the machine.
      generateHardwareConfig = true;
      luksDevices = [
        "cryptroot"
        "vault"
      ];
      passwords = "firstboot";
    };
  };

  hostsFile = pkgs.writeText "sunflake-installer-hosts.json" (
    builtins.toJSON {
      inherit privateInputs;
      hosts = installerHosts;
    }
  );

  sunflakeInstall = pkgs.callPackage ./_package.nix { hostsPath = hostsFile; };

  # The break-glass agent: a bash script over curl and jq, both already on the
  # ISO. It carries no endpoint and no key -- those are given on the machine.
  sunflakeAsk = pkgs.writeShellApplication {
    name = "sunflake-ask";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
    ];
    text = builtins.readFile ./sunflake-ask.sh;
  };

  # disko's plain-file mode evaluates a wrapper that must not use the module
  # system; the check asserts its shape for every host above.
  diskoWrapper = ./_disko-wrapper.nix;
in
{
  perSystem =
    { system, ... }:
    lib.optionalAttrs (system == "x86_64-linux") {
      # `nix flake check` builds this, which runs `go test`.
      packages.sunflake-install = sunflakeInstall;

      # `nix develop .#installer`: Go for working on modules/installer/src.
      devShells.installer = pkgs.mkShell {
        packages = [
          pkgs.go
          pkgs.gopls
        ];
      };
    };

  flake.nixosConfigurations.installer = lib.nixosSystem {
    inherit system;

    modules = [
      (inputs.nixpkgs.outPath + "/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix")

      (
        { pkgs, ... }:
        {
          # The minimal CD does not enable flakes globally. `nixos-install
          # --flake` passes the flags itself, but `nix eval` / `nix build` on
          # the live system need them.
          nix.settings.experimental-features = [
            "nix-command"
            "flakes"
          ];

          # Match core's setting (NixOS 26.11 flips the default to false).
          boot.zfs.forceImportRoot = false;

          # disko is the partitioner. Do *not* import
          # `disko.nixosModules.disko`: it would take over the live ISO's
          # fileSystems and LUKS definitions. `openssl passwd` hashes the
          # account passwords for the first-boot service. `vim`/`nano` are
          # escape hatches.
          environment.systemPackages = [
            inputs.disko.packages.${system}.disko
            sunflakeInstall
            sunflakeAsk
            pkgs.openssl
            pkgs.vim
            pkgs.nano
          ];

          # A root shell on the console: the installer runs as root.
          services.getty.autologinUser = lib.mkForce "root";

          # Start the installer on tty1 once. When it exits — done, failed, or
          # quit — the login shell continues to a root prompt on the same tty,
          # and tty2+ are normal root shells throughout (Ctrl-Alt-F2) for a
          # manual `nmcli` or a look around.
          system.activationScripts.sunflakeInstaller = ''
            install -d -m 700 /root
            cat > /root/.bash_profile <<'PROFILE'
            if [ "$(tty)" = "/dev/tty1" ] && [ ! -e /run/sunflake/done ]; then
              echo "Starting the sunflake installer. Ctrl-C leaves a root shell here;"
              echo "Ctrl-Alt-F2 opens another shell to set up the network by hand."
              /run/current-system/sw/bin/sunflake-install
            fi
            PROFILE
          '';

          isoImage.volumeID = "sunflake-installer";

          # The payload: this repo at the built commit, and the locked input
          # sources from flake.lock. The live system mounts this volume at
          # /iso, so the paths below are /iso/sunflake and /iso/repos/<name>.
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
        }
      )
    ];
  };

  # Top-level rather than `packages.installerIso`: a package there would force
  # the installer while a host that reads `self.packages` is evaluated.
  flake.installerIso = self.nixosConfigurations.installer.config.system.build.isoImage;

  # What modules/checks/installer reads, so the host table and the wrapper
  # each have one definition. Not a standard output, so `nix flake check`
  # does not follow it.
  flake.installer = {
    hosts = installerHosts;
    diskoWrapper = diskoWrapper;
  };
}
