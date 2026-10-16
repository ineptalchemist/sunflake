# `server` — headless.
{ ... }: {
  flake.nixosModules.serverConfiguration = { ... }: {
    key = "sunflake:serverConfiguration";

    imports = [ ./_hardware-configuration.nix ];

    # --- Identity
    networking.hostName = "server";
    time.timeZone = "UTC";

    # --- Users
    users.users.oca = {
      isNormalUser = true;
      extraGroups = [
        "wheel"
        "networkmanager"
      ];
    };

    # --- Remote access
    services.openssh.enable = true;

    # Key-only. Turning off PasswordAuthentication alone is not enough:
    # KbdInteractiveAuthentication is a second password route while UsePAM is
    # on, which is the default.
    services.openssh.settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };

    # The only way in — no account password, no root key. Committed on purpose
    # (public keys are not secrets; the repo is private); replace if the
    # workstation's key rotates.
    users.users.oca.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFL9C2IOXVYkxvICGwcatbf6rWOVZlNIyF/USiRK9qQc"
    ];
  };
}
