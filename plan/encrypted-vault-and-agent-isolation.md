# Plan: encrypted vault + agent isolation

Status: **draft; partly superseded.** Written 2026-10-17. The disk layout is
superseded by [`docs/partitioning.md`](../docs/partitioning.md); the single
`agent` account is superseded by the shared `buddy` account in
[`sunflake-buddy-user.md`](sunflake-buddy-user.md); the runtime comparison is in
[`docs/srt.md`](../docs/srt.md). The threat model and the sops-nix notes below
are still the reference.

## Goal

Two deliberately separate properties:

1. **Storage** — an encrypted data volume, unreadable when the machine is off
   or the disk is removed.
2. **Authority** — a UID boundary so an agent that drives system building can
   edit the configuration but cannot read the material *while the machine is
   unlocked*.

Encryption does nothing for (2): once a volume is mounted, any process running
as its owner can read it. The boundary has to be a different UID, not a mount
option. The sandbox/namespace alternatives were considered and rejected for the
long-lived workspace; `ricebuddy` and `srt` now cover that layer separately.

## Decisions recorded

| question | decision |
| --- | --- |
| vault unlock | passphrase, reused with root: `boot.initrd.luks.reusePassphrases = true`, one boot prompt opens both |
| agent authority | agent proposes, human applies — the agent edits and builds; the human runs `sudo nixos-rebuild switch` |
| agent isolation | dedicated UID, not a root-owned vault |
| interface | both interactive (TUI attached to a server) and headless |

Deferred rather than rejected: a FIDO2/YubiKey slot
(`systemd-cryptenroll --fido2-device=auto`), backups of `/data`, and a decision
between one real password for the agent account and a locked account started by
systemd.

## Vault design

The old orphaned swap partition (`nvme0n1p3`, LUKS UUID
`9c5711d6-e922-4cb2-842c-62faa1ef1acf`, 34.2 G) was the proposed home:

```nix
boot.initrd.luks.devices.vault = {
  device = "/dev/disk/by-uuid/9c5711d6-e922-4cb2-842c-62faa1ef1acf";
  # allowDiscards deliberately unset: TRIM leaks which blocks are in use.
};
boot.initrd.luks.reusePassphrases = true;

fileSystems."/data" = {
  device = "/dev/mapper/vault";
  fsType = "ext4";
  options = [ "noatime" ];
};
```

Proposed layout inside it:

- `/data/private` — `0700 user` — personal files and non-sops keys. The sops
  age identity is on root; see [Secrets](#secrets).
- `/data/agent` — `0700 agent` — the agent's own encrypted workspace.
- `/data/shared` — group `dev`, `rwX` — shared work.

`boot.initrd.luks.devices` is initrd-only, but it is the only first-class path;
there is no `crypttab` option. Unlocking in initrd also orders sops activation.

## Secrets

> **Update 2026-10-29:** `portable` now implements this. `sops-nix` is in the
> flake, `secrets/portable.yaml` holds the account password hashes, and the host
> age key is at `/var/lib/sops-nix/key.txt` (`0600 root`). `tower` and `server`
> are not wired yet.

- Add `sops-nix` with `inputs.nixpkgs.follows = "nixpkgs"`.
- Commit ciphertext (`secrets/<host>.yaml`); agents may read and edit it, and it
  is useless without the age key.
- Keep the age identity on root at `/var/lib/sops-nix/key.txt` (`0600 root`),
  not on the vault: activation must not depend on `/data` being unlocked. See
  [`../docs/partitioning.md`](../docs/partitioning.md).
- Materialise plaintext only under `/run/secrets/<name>` (tmpfs), with the
  owner/mode the service needs. Account password hashes use
  `/run/secrets-for-users`, because they are needed before `users` activation.

Net: an agent can contribute a secret blind, and can never read the plaintext.

## The OpenCode split

The TUI and the tool execution do not have to share a UID:

- `opencode serve` runs as `agent`, bound to loopback, with the rig entrypoint's
  `OPENCODE_CONFIG` so the same permissions and MCP apply.
- The human TUI attaches with `opencode --server http://127.0.0.1:4096`; tool
  calls execute in the agent process.
- Headless runs use the same server.
- In the human account, `opencode service set disabled true` prevents a second,
  human-owned server from starting silently.

This keeps the theme, clipboard and terminal on the human side while moving the
blast radius to the agent UID.

## Why the review gate is the real boundary

- An agent with write access to the repo has deferred root code execution: a
  module can run arbitrary activation scripts. The `dev` group moves the
  boundary onto **reading the diff** before `sudo nixos-rebuild switch`.
- A narrow sudoers rule for `nixos-rebuild` is not narrow — it is root.
- Encryption protects the powered-off disk. It does not protect an unlocked
  machine; that is the UID boundary's job.
- Losing the passphrase loses both root and `/data`. Keep it in a password
  manager and plan a separate encrypted backup.

## What changed since this plan

- `plan/sunflake-buddy-user.md` chooses one shared `buddy` account for all rigs,
  with bwrap shaping per-rig access, instead of one `agent` account.
- `docs/srt.md` covers the opt-in Anthropic sandbox runtime, which keeps shared
  state under `~/.local/state/srt-opencode`.
- `docs/partitioning.md` replaces the ext4 `/data` idea with a btrfs agent pool
  that survives a root reinstall.
