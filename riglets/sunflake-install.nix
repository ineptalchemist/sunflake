# Riglet: installing sunflake on a machine.
#
# The procedure, and the four places it fails quietly rather than loudly. The
# build and check loop afterwards is the `sunflake-conventions` riglet's business.
self:
{
  pkgs,
  lib,
  config,
  riglib,
  ...
}:
{
  config.riglets.sunflake-install = {
    meta = {
      description = "Install sunflake onto a machine for the first time: Secure Boot, the hardware configuration, nixos-install, and the steps that fail silently";
      intent = "playbook";
      disclosure = lib.mkDefault "lazy";
      status = "stable";
      version = "0.1.0";
      keywords = [
        "sunflake"
        "install"
        "nixos-install"
        "nixos-generate-config"
        "uefi"
        "secure-boot"
      ];
      whenToUse = [
        "installing sunflake on a machine for the first time"
        "a first boot fails, or the machine cannot find its root filesystem"
        "regenerating a host's hardware configuration after a hardware change"
        "the installer cannot see the internal disk"
      ];
    };

    docs = ./docs/sunflake-install;

    # `nixos-generate-config` is already in a NixOS host's system profile, so
    # this is about the allow-list as much as the binary: the generated
    # `permission.bash` only pre-allows the rig's own tools. nixos-install-tools
    # carries generate-config, install and enter.
    tools.unwrapped = [ pkgs.nixos-install-tools ];
  };
}
