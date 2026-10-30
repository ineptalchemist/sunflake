# Backups

Status: tools installed; the scheduled off-machine target is still a decision.

`snapper` on `portable` snapshots `/home` and `/srv` hourly, and NixOS
generations own `/`. Both are rollback tools on the same disk. Neither survives
a lost disk, a stolen laptop or a filesystem that will not mount. This page is
about the copy that leaves the machine.

## What is installed

- **`pika-backup`** — the GUI, on both graphical hosts. It creates and restores
  borg repositories, usually on an external disk. This is the low-friction
  first step: plug in a disk, choose folders, set a passphrase, keep the disk
  offline when it is not backing up.
- **`restic`** — the scriptable CLI, on every host. Use it for a scheduled
  timer once the destination is stable.

The tools are deliberately not wired to a destination yet. A timer pointed at
a path nobody has chosen fails silently, and a backup nobody has restored from
is not a backup.

## Pick a target

1. **External disk (recommended first).** `pika-backup` or `restic` to a USB
   disk that lives away from the machine when idle. It is the cheapest way to
   cover the "disk died" and "laptop stolen" cases. Encrypt the repository;
   borg and restic both do this themselves.
2. **`server` over SFTP.** `restic` to `user@server:/srv/backups/<host>`. The
   server is key-only, so this needs no new credentials, but it must be
   running and have space. This covers a lost workstation, not a lost server.
3. **Off-site object storage.** `restic` to S3/B2/another provider. This is the
   only option that covers fire, theft and a lost site; it needs a provider
   account and a repository password in sops.

Do not use a second directory on the same disk, and do not point the backup at
`/data`: that vault is on the same physical machine.

## Declarative restic, once a target exists

NixOS has a `services.restic.backups` module that creates the timer, the
service and the repository initialisation. The repository password belongs in
sops, never in this file. The shape is:

```nix
sops.secrets."restic-password" = {
  owner = "user";
  mode = "0400";
};

services.restic.backups.home = {
  user = "user";
  repository = "sftp:user@server:/srv/backups/portable";
  passwordFile = config.sops.secrets."restic-password".path;
  initialize = true;
  paths = [
    "/home/user"
    "/srv/buddy"
  ];
  exclude = [
    "/home/user/.cache"
    "/home/user/.local/share/Trash"
    "/home/user/.var/app/*/cache"
  ];
  timerConfig = {
    OnCalendar = "daily";
    Persistent = true;
    RandomizedDelaySec = "1h";
  };
};
```

Add the encrypted `restic-password` entry to `secrets/<host>.yaml` with the
admin key that lives outside this repository. A restore without that password
is impossible, so keep a copy with the other recovery material.

## Test the restore

Before trusting any schedule, restore one file to a scratch directory:

```sh
restic -r <repository> snapshots
restic -r <repository> restore latest --target /tmp/restore-test --include /home/user/Documents
```

Then delete `/tmp/restore-test`. A backup is only proven by a restore.
