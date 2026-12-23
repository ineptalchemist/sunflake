# The data manifest the installer reads. The installer itself — the live ISO,
# `sunflake-install` and its VM tests — lives in its own repository,
# github:ineptalchemist/sunflake-installer, which consumes this flake as an
# input and evaluates `inputs.sunflake.installer`. This module carries only
# that data: the host table the installer may install, and the locked sources
# of the private flake inputs the installer puts on the stick.
{ inputs, ... }:
let
  inherit (inputs.nixpkgs) lib;

  # The five flake inputs the installer carries alongside this repo; the
  # installer overrides them by path, which is what avoids a token on the
  # installer. Keep this in sync with the flake inputs.
  privateInputs = [
    "buddybox"
    "ricebuddy"
    "codebuddy"
    "notebuddy"
    "rootbuddy"
  ];

  # What the installer may install. Paths are relative to the flake root.
  # `luksDevices` must name the `name` of every LUKS device in the host's
  # _disko.nix (empty for an unencrypted layout) — the installer repo's
  # host-contract check (`nix/checks/host-contract.nix`, exposed as
  # `checks.installer` there) asserts it.
  #
  # `passwords` is how the accounts get a password. `firstboot`: the installer
  # writes hashes and this tree's nixosModules.firstboot applies them after the
  # accounts exist. There is deliberately no host here that uses sops yet: that
  # needs the host age key restored before the wipe, which is not built.
  #
  # `desktopHome` names the base desktop Home Manager configuration the
  # installer prebuilds and stages for first boot. It is explicit rather than
  # derived from the host name: the full `user@<host>` profile adds the optional
  # app/agent suite and is left for a later `rebuild home`.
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
      desktopHome = "user@tower-amd-desktop";
    };
    tower-amd-plain = {
      diskoConfig = "modules/hosts/tower-amd-plain/_disko.nix";
      hardwareConfig = "modules/hosts/tower-amd-plain/_hardware-configuration.nix";
      # Real for the current tower hardware; the installer still regenerates
      # it on the target machine.
      generateHardwareConfig = true;
      # Unencrypted layout: no LUKS passphrase is asked for this host.
      luksDevices = [ ];
      passwords = "firstboot";
      desktopHome = "user@tower-amd-plain-desktop";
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
      desktopHome = "user@tower-nvidia-desktop";
    };
  };

  # Every explicit GPT partition label a host's disko layout declares, in a
  # stable order. Labels are global in /dev/disk/by-partlabel, so the
  # installer checks these against every other attached disk before wiping
  # the target. Missing labels come through as empty strings and fail the
  # installer's host-contract check.
  diskoPartitionLabels =
    diskConfig:
    let
      cfg = import diskConfig;
      disks = builtins.attrValues (cfg.disko.devices.disk or { });
      labelsOfDisk =
        disk: map (partition: partition.label or "") (builtins.attrValues (disk.content.partitions or { }));
    in
    lib.sort builtins.lessThan (lib.concatMap labelsOfDisk disks);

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

  # `./..` is this file's directory's parent: the flake root, so each
  # `diskoConfig` path resolves against the tree the installer locked.
  installerHosts = lib.mapAttrs (
    _name: host:
    host
    // {
      mountPoints = diskoMountPoints (./.. + "/${host.diskoConfig}");
      partitionLabels = diskoPartitionLabels (./.. + "/${host.diskoConfig}");
    }
  ) installerHostsRaw;

in
{
  # The one data contract with the installer repo. Not a standard output, so
  # `nix flake check` does not follow it.
  flake.installer = {
    hosts = installerHosts;
    repos = map (name: {
      inherit name;
      source = inputs.${name}.outPath;
    }) privateInputs;
  };
}
