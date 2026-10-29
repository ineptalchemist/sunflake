# Declarative secrets.
#
# The machine's age key stays on root at /var/lib/sops-nix/key.txt (0600 root),
# not in the vault: activation must not depend on /data being unlocked. The
# encrypted YAML lives in secrets/; plaintext only exists under /run.
#
# `neededForUsers` is what makes `hashedPasswordFile` work: sops-nix runs before
# NixOS creates the accounts, so the hash is already at the path user activation
# reads. `users.mutableUsers = false` makes the encrypted file the source of
# truth; `passwd` no longer changes the password.
{ inputs, ... }:
{
  flake.nixosModules.sops = { config, ... }: {
    key = "sunflake:sops";

    imports = [ inputs.sops-nix.nixosModules.sops ];

    sops.age.keyFile = "/var/lib/sops-nix/key.txt";
    # We use the explicit key above; do not also derive age/GPG keys from the
    # host's SSH keys.
    sops.age.sshKeyPaths = [ ];
    sops.gnupg.sshKeyPaths = [ ];

    sops.secrets."user-password".neededForUsers = true;
    sops.secrets."root-password".neededForUsers = true;

    users.users.user.hashedPasswordFile =
      config.sops.secrets."user-password".path;
    users.users.root.hashedPasswordFile =
      config.sops.secrets."root-password".path;

    users.mutableUsers = false;
  };
}
