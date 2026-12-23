# The terminal toolbelt. Packages only — everything that needs configuration of
# its own stays with the user config (`home/shell.nix`, via `programs.*`) or in a
# feature module, which is the split core's own package list describes.
#
# Imported by core, so every host carries it: `server` included, because the
# toolbelt is not part of the graphical layer.
#
# Deliberately absent here, and why:
#   * htop     — btop (in core) covers it. Caelestia's theming engine can write
#                both, so this is a taste decision, not a capacity one.
#   * networkmanagerapplet — the shell's bar already has a network widget; a
#                second tray icon is noise. Same argument would apply to
#                blueman's applet (home/desktop.nix installs only the manager).
#   * gpu-screen-recorder — only `caelestia record` wants it; the CLI's wrapper
#                carries it and modules/features/recording provides the setcap
#                gsr-kms-server.
{ ... }: {
  flake.nixosModules.cli = { pkgs, ... }: {
    key = "sunflake:cli";

    environment.systemPackages = with pkgs; [
      # Files and search
      eza
      bat
      fzf
      zoxide
      yazi
      ncdu
      trash-cli

      # Data and backup
      jq
      yq-go
      restic # the scriptable half of the backup story; docs/backup.md

      # System and process inspection
      procs
      dust
      duf
      fastfetch
      tealdeer
      lsof
      inxi # support-style hardware/OS summary

      # Disks and health
      smartmontools # smartctl
      nvme-cli # nvme

      # Network
      dnsutils # dig

      # Archives. `unzip`, `tar` and `zstd` are already in core; p7zip is the
      # stale 17.06 fork, `_7zz` is upstream 7-Zip (the underscore is because
      # the attribute cannot start with a digit).
      zip
      _7zz

      # Nix store and generations
      nix-output-monitor # nom
      nvd
      nix-tree
      nix-index # `comma` and `nix-locate` read the index it builds
      comma # `,` — useless until `nix-index` has run once
    ];

    # mtr is not in the list above: the plain package gives a binary that fails
    # for a normal user, and this is the module that creates the setcap wrapper.
    programs.mtr.enable = true;
  };
}
