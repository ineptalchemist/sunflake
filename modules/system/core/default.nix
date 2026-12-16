# Umbrella module: the baseline every host imports as `self.nixosModules.core`.
#
# It composes the thin system modules below and adds what is genuinely shared
# by all three machines. Host-specific settings stay in modules/hosts/*.
{
  self,
  ...
}:
{
  flake.nixosModules.core = { pkgs, lib, ... }: {
    # flake-parts deduplicates modules that carry the same `key`. Cheap
    # insurance once bundles start importing each other.
    key = "sunflake:core";

    # The generated hardware-configuration.nix also sets this; mkDefault here
    # keeps the module tree evaluable before that file exists on a host.
    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

    # NixOS 26.11 flips this default to false; set it now so the tree does not
    # warn and an imported root pool can never be forced.
    boot.zfs.forceImportRoot = false;

    # Allow only the unfree packages the features actually pull in, by name,
    # instead of `allowUnfree = true`. `tower-nvidia`'s driver needs both
    # nvidia entries (the driver and its control panel); add names here as
    # further features require them.
    nixpkgs.config.allowUnfreePredicate =
      pkg:
      builtins.elem (lib.getName pkg) [
        "nvidia-x11"
        "nvidia-settings"
      ];

    imports = with self.nixosModules; [
      boot
      hardware
      memory
      locale
      network
      nix
      cli
      logind
      maintenance
    ];

    # Baseline CLI and diagnostic tooling shared by every host. Anything that
    # bundles its own configuration belongs in modules/features/ instead.
    environment.systemPackages = with pkgs; [
      git
      gh
      vim
      nano
      ripgrep
      fd
      btop
      tree
      file
      unzip
      curl
      wget
      pciutils # lspci
      usbutils # lsusb
      lm_sensors # sensors
    ];

    system.stateVersion = "26.05";
  };
}
