# Machine-specific configuration for `server` — headless.
{ ... }: {
  flake.nixosModules.serverConfiguration = { ... }: {
    key = "sunflake:serverConfiguration";

    # Generated on the machine, then committed:
    #   sudo nixos-generate-config --show-hardware-config \
    #     > modules/hosts/server/_hardware-configuration.nix
    imports = [ ./_hardware-configuration.nix ];

    # --- Identity -----------------------------------------------------------
    networking.hostName = "server";
    time.timeZone = "UTC";

    # --- Users --------------------------------------------------------------
    users.users.oca = {
      isNormalUser = true;
      extraGroups = [ "wheel" "networkmanager" ];
    };

    # --- Remote access ------------------------------------------------------
    services.openssh.enable = true;

    # Key-only SSH. The sshd module defaults PasswordAuthentication to true,
    # which would expose a password login on a machine with no password set.
    # The physical console (or the installer shell before first reboot) is the
    # way to install the first key.
    services.openssh.settings.PasswordAuthentication = false;

    # firewall stays on with no ports open from core; open what a service
    # needs here, e.g. `networking.firewall.allowedTCPPorts = [ 22 ];` is
    # already implied by openssh.enable.
  };
}
