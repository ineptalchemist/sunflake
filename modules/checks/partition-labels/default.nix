# Guards GPT partition labels across every disko-backed host, including
# `portable` (which the installer's host table does not list). Disko's default
# `disk-main-*` labels are shared by all hosts, so /dev/disk/by-partlabel can
# resolve /boot to another disk's ESP. Every partition must carry an explicit
# per-host label that is valid GPT text and unique across hosts.
{ self, inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      pkgs = inputs.nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;

      hosts = builtins.attrNames self.nixosConfigurations;
      disksOf =
        host:
        let
          config = self.nixosConfigurations.${host}.config;
          disko = config.disko or { };
        in
        disko.devices.disk or { };
      labelsOfHost =
        host:
        lib.concatMap (
          disk: map (partition: partition.label or "") (builtins.attrValues (disk.content.partitions or { }))
        ) (builtins.attrValues (disksOf host));

      entries = lib.concatMap (
        host:
        map (label: {
          inherit host label;
        }) (labelsOfHost host)
      ) hosts;

      validLabel = label: label != "" && lib.stringLength label <= 36;
      expectedPrefix = host: "sunflake-${host}-";

      hostProblems = lib.concatMap (
        entry:
        lib.optional (!(validLabel entry.label))
          "${entry.host}: invalid partition label '${entry.label}' (must be non-empty and at most 36 characters)"
        ++ lib.optional (
          validLabel entry.label && builtins.match "[A-Za-z0-9][A-Za-z0-9._-]*" entry.label == null
        ) "${entry.host}: partition label '${entry.label}' has characters the installer rejects"
        ++
          lib.optional (!(lib.hasPrefix (expectedPrefix entry.host) entry.label))
            "${entry.host}: partition label '${entry.label}' must start with '${expectedPrefix entry.host}' (explicit per-host label, not disk-main-*)"
      ) entries;

      missingProblems = map (host: "${host}: disko layout declares no partition labels") (
        builtins.filter (host: disksOf host != { } && labelsOfHost host == [ ]) hosts
      );

      duplicateGroups = lib.filterAttrs (_: xs: builtins.length xs > 1) (
        lib.groupBy (entry: entry.label) (builtins.filter (entry: entry.label != "") entries)
      );
      duplicateProblems = lib.mapAttrsToList (
        label: xs:
        "partition label '${label}' is used more than once (${
          lib.concatStringsSep ", " (map (e: e.host) xs)
        })"
      ) duplicateGroups;

      problems = hostProblems ++ missingProblems ++ duplicateProblems;
    in
    {
      checks.partition-labels = pkgs.runCommand "sunflake-partition-labels-check" { } ''
        set -eu
        ${lib.concatMapStringsSep "\n" (p: "echo \"error: ${p}\" >&2") problems}
        ${if problems == [ ] then "touch $out" else "exit 1"}
      '';
    };
}
