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
      extraGroups = [
        "wheel"
        "networkmanager"
      ];
    };

    # --- Remote access ------------------------------------------------------
    services.openssh.enable = true;

    # Key-only SSH — which takes all of these together, because both auth
    # methods below default to TRUE in the sshd module:
    #  - PasswordAuthentication: the obvious one.
    #  - KbdInteractiveAuthentication: with UsePAM (default true) this is a
    #    second route to a password login, so leaving it on quietly defeats
    #    the line above.
    # Root keeps the upstream `prohibit-password` default and no root key is
    # installed, so remote deploys go through oca + sudo:
    #   nixos-rebuild switch --use-remote-sudo \
    #     --target-host oca@server --flake .#server
    services.openssh.settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
    };

    # Without a key here the machine is unreachable: key-only SSH, and no
    # password on the account to fall back on. The key below is the authoring
    # box's (~/.ssh/id_ed25519.pub on the WSL workstation) — a public key is
    # not a secret, so it is committed to this private repo. Replace it if the
    # workstation's key is ever rotated; the installer shell over the console
    # is the way back in if you ever lock yourself out.
    users.users.oca.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFL9C2IOXVYkxvICGwcatbf6rWOVZlNIyF/USiRK9qQc"
    ];

    # firewall stays on with no ports open from core; openssh.enable already
    # opens 22.
  };
}
