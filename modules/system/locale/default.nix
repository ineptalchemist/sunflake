# Locale defaults. Every value is mkDefault so a host can override it
# without touching this module (see modules/hosts/*/configuration.nix).
{ ... }: {
  flake.nixosModules.locale = { lib, ... }: {
    key = "sunflake:locale";

    time.timeZone = lib.mkDefault "UTC";
    i18n.defaultLocale = lib.mkDefault "en_US.UTF-8";
    console.keyMap = lib.mkDefault "us";
  };
}
