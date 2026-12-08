# Guards the installer's disko wrapper and the host table it serves.
#
# disko's plain-file mode imports the wrapper file and reads `disko.devices`
# from the result without the module system, so a wrapper built from `imports`
# or `lib.mkForce` evaluates to something incomplete and disko fails *after*
# the installer has started — the v1 installer failed exactly this way, at the
# partitioning step. This check imports the wrapper the same way disko does,
# for every host the installer offers, and fails the build if its shape is
# wrong. It also pins the two facts the engine relies on and cannot check
# before a wipe: that `luksDevices` names exactly the LUKS devices in the
# layout, and that the host imports the first-boot password service.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;

      wrapper = self.installer.diskoWrapper;
      testDevice = "/dev/sunflake-test-disk";

      # The LUKS partitions of a wrapped layout, by device name.
      luksPartitions =
        disk: lib.filterAttrs (_: p: (p ? content) && p.content.type == "luks") disk.content.partitions;

      # Every LUKS device in the layout must get a passphrase file, and nothing
      # else may change: the device path and the password files are the whole
      # delta from the host's committed `_disko.nix`.
      problemsFor =
        name:
        let
          cfg = import wrapper {
            device = testDevice;
            hostDisko = ../../hosts/${name}/_disko.nix;
          };
          disks = cfg.disko.devices.disk or { };
          disko = import ../../hosts/${name}/_disko.nix;
          wrappedLuks = lib.concatMap (d: builtins.attrNames (luksPartitions d)) (builtins.attrValues disks);
          baseLuks = lib.concatMap (d: builtins.attrNames (luksPartitions d)) (
            builtins.attrValues disko.disko.devices.disk
          );

          hasOverride =
            v: lib.isAttrs v && (v ? _type || v ? _module || lib.any hasOverride (builtins.attrValues v));
        in
        lib.flatten [
          (lib.optional (disks == { }) "${name}: the wrapper produced no disko.devices.disk")
          (lib.optional (hasOverride cfg) "${name}: the wrapper still contains module-system values (imports / mkForce); disko's plain-file mode ignores them")
          (lib.mapAttrsToList (
            dname: d:
            lib.optional (
              d.device != testDevice
            ) "${name}: disk '${dname}.device' is not the installer's device (got ${toString d.device})"
          ) disks)
          (lib.optional (wrappedLuks != baseLuks)
            "${name}: the wrapper changed the set of LUKS devices (${toString wrappedLuks} vs ${toString baseLuks})"
          )
          (lib.concatMap (d: [
            (lib.mapAttrsToList (
              pname: p:
              lib.optional ((p.content.passwordFile or "") != "/run/sunflake/luks-${p.content.name}.pass")
                "${name}: LUKS partition '${pname}' has passwordFile '${
                  p.content.passwordFile or "<unset>"
                }', expected /run/sunflake/luks-${p.content.name}.pass"
            ) (luksPartitions d))
          ]) (builtins.attrValues disks))
        ];

      hostProblems =
        let
          hosts = self.installer.hosts;
        in
        lib.flatten (
          lib.mapAttrsToList (
            name: host:
            let
              system = self.nixosConfigurations.${name}.config;
            in
            problemsFor name
            ++ [
              (lib.optional (
                host.passwords != "firstboot"
              ) "${name}: passwords is '${host.passwords}'; the engine only implements 'firstboot'")
              (lib.optional (!(system.systemd.services ? sunflake-firstboot-passwords))
                "${name}: does not import self.nixosModules.firstboot, so a fresh install has no account password"
              )
              (lib.optional (!system.users.mutableUsers)
                "${name}: users.mutableUsers is false; the first-boot password service could not apply its hashes"
              )
              (lib.optional (
                builtins.sort (a: b: a < b) host.luksDevices != builtins.sort (a: b: a < b) (
                  lib.concatMap (d: builtins.attrNames (luksPartitions d)) (
                    builtins.attrValues (import ../../hosts/${name}/_disko.nix).disko.devices.disk
                  )
                )
              ) "${name}: luksDevices in the installer host table do not match the LUKS devices in _disko.nix")
            ]
          ) hosts
        );

      problems = lib.unique hostProblems;
    in
    {
      checks.installer = pkgs.runCommand "sunflake-installer-check" { } ''
        set -eu
        ${lib.concatMapStringsSep "\n" (p: "echo \"error: ${p}\" >&2") problems}
        ${if problems == [ ] then "touch $out" else "exit 1"}
      '';
    };
}
