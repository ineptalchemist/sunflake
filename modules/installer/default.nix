# The install medium: a minimal NixOS live ISO carrying this repository and the
# five flake inputs, plus `sunflake-install` — a terminal UI over the
# steps in docs/install.md. It does *not* carry a pre-built system: the install
# is a normal `nixos-install --flake`, built from the sources on the stick, so
# it needs a network. The design is plan/sunflake-installer-v4-plan.md,
# building on plan/sunflake-installer-v3-plan.md.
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
  # device in the host's _disko.nix (empty for an unencrypted layout) —
  # modules/checks/installer asserts it.
  #
  # `passwords` is how the accounts get a password. `firstboot`: the installer
  # writes hashes and self.nixosModules.firstboot applies them after the
  # accounts exist. There is deliberately no host here that uses sops yet: that
  # needs the host age key restored before the wipe, which is not built.
  installerHostsRaw = {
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
    tower-amd-plain = {
      diskoConfig = "modules/hosts/tower-amd-plain/_disko.nix";
      hardwareConfig = "modules/hosts/tower-amd-plain/_hardware-configuration.nix";
      # The committed file is a placeholder: regenerate it on the machine.
      generateHardwareConfig = true;
      # Unencrypted layout: no LUKS passphrase is asked for this host.
      luksDevices = [ ];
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

  # Every mountpoint a host's disko layout declares, translated under /mnt,
  # with /mnt first. The engine checks and chmods these after partitioning and
  # installing, so a layout without /data (tower-amd-plain) has no /mnt/data.
  diskoMountPoints =
    diskConfig:
    let
      collect =
        v:
        if builtins.isAttrs v then
          lib.optional (v ? mountpoint && builtins.isString v.mountpoint) v.mountpoint
          ++ lib.concatMap collect (lib.attrValues v)
        else if builtins.isList v then
          lib.concatMap collect v
        else
          [ ];
      points = lib.unique (
        map (mp: if mp == "/" then "/mnt" else "/mnt" + mp) (collect (import diskConfig))
      );
      rest = builtins.sort builtins.lessThan (builtins.filter (mp: mp != "/mnt") points);
    in
    lib.optionals (builtins.elem "/mnt" points) [ "/mnt" ] ++ rest;

  installerHosts = lib.mapAttrs (
    _name: host: host // { mountPoints = diskoMountPoints (../.. + "/${host.diskoConfig}"); }
  ) installerHostsRaw;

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

  # The live system both ISOs share. The ssh variant adds a server and a key.
  installerLive = { pkgs, ... }: {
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
  };

  # A debugging variant of the same ISO: root can log in over ssh on port 2222
  # with a throwaway key, so an agent can drive the installer on a machine whose
  # console is hard to type on. A separate output, so the default installer
  # carries no ssh server and no key at all. The key is public, not a secret,
  # but it does grant root on any machine booting this ISO: `pkill sshd` when
  # done, and the next boot has no server running.
  installerSshKeys = [
    # tower-temp: the original throwaway debug key.
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICO+FPIuEyGCW/oxfkgJIyjpukwnsw1wgQ7pp4jdNDbE tower-temp"
    # portable-agent-tower: the agent's key during the v4 experiment.
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJJyRCw3lS2ButfxRC9bTHs2wivKJHCIfZajBFdkQyRv portable-agent-tower"
  ];
  installerSshLive = { ... }: {
    services.openssh = {
      enable = true;
      ports = [ 2222 ];
      settings = {
        PermitRootLogin = "prohibit-password";
        PasswordAuthentication = false;
      };
    };
    users.users.root.openssh.authorizedKeys.keys = installerSshKeys;
  };

  mkInstaller =
    extraModules:
    lib.nixosSystem {
      inherit system;
      modules = [
        (inputs.nixpkgs.outPath + "/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix")
        installerLive
      ]
      ++ extraModules;
    };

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

  # Top-level rather than `packages.installerIso`: a package there would force
  # the installer while a host that reads `self.packages` is evaluated.
  flake.nixosConfigurations.installer = mkInstaller [ ];
  flake.nixosConfigurations.installer-ssh = mkInstaller [ installerSshLive ];
  flake.installerIso = self.nixosConfigurations.installer.config.system.build.isoImage;
  flake.installerSshIso = self.nixosConfigurations.installer-ssh.config.system.build.isoImage;

  # What modules/checks/installer reads, so the host table and the wrapper
  # each have one definition. Not a standard output, so `nix flake check`
  # does not follow it.
  flake.installer = {
    hosts = installerHosts;
    diskoWrapper = diskoWrapper;
    repos = map (name: {
      inherit name;
      source = inputs.${name}.outPath;
    }) privateInputs;
  };
}
