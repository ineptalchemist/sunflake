# Locale defaults. Every value is mkDefault so a host can override it
# without touching this module (see modules/hosts/*/configuration.nix).
{ ... }: {
  flake.nixosModules.locale = { lib, ... }: {
    key = "sunflake:locale";

    time.timeZone = lib.mkDefault "UTC";
    i18n.defaultLocale = lib.mkDefault "en_US.UTF-8";
    # One layout for the console, the initrd's LUKS prompt and the session
    # (home/hypr/hyprland/input.lua). modules/checks/luks-prompt fails if the
    # initrd and XKB layouts drift from this; docs/boot-prompt.md has the policy.
    console.keyMap = lib.mkDefault "us";
  };
}
