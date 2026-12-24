# Storage and the agent workspace

Status: **implemented** in `modules/hosts/portable/_disko.nix` (2026-10-23) and
**applied to `portable`** on 2026-10-26. `tower-amd`, `tower-nvidia` and `server` have not been
migrated. [`install.md`](install.md) is the install runbook.

The layout is one LUKS + btrfs pool with subvolumes, plus a separate encrypted
vault. The earlier proposal — a second agent LUKS pool, one system user per
buddy, and per-buddy quotas — was dropped: disk exhaustion is not the threat,
snapshots and rollback are worth more than a hard size ceiling, and the boundary
that matters is agents versus the human, not agent versus agent. The details of
that decision are in
[`../plan/encrypted-vault-and-agent-isolation.md`](../plan/encrypted-vault-and-agent-isolation.md)
(partly superseded) and the notes indexed by
[`../plan/README.md`](../plan/README.md).

## Disk

`nvme0n1`, ~953.9 GiB, GPT, UEFI:

| partition | size | content | mount |
| --- | --- | --- | --- |
| `p1` | 1 GiB | ESP, vfat | `/boot` |
| `p2` | 824 GiB | LUKS2 `cryptroot` → btrfs | see subvolumes |
| `p3` | remainder (~128 GiB) | LUKS2 `vault` → btrfs | `/data` |

No swap, no `@log`. Root is LUKS-encrypted; the vault is a second, independent
LUKS device.

### Root pool (`p2`)

| subvolume | mount | contents |
| --- | --- | --- |
| `@` | `/` | system; NixOS generations, not snapshots, are its rollback |
| `@nix` | `/nix` | store |
| `@home` | `/home` | `/home/{user,buddy}` |
| `@home/.snapshots` | — | snapper's snapshots of `/home` |
| `@agents` | `/agents` | the agent workspace and notes (below) |
| `@agents/.snapshots` | — | snapper's snapshots of `/agents` |

Mount options: `compress=zstd,noatime`. The ESP uses `fmask=0077,dmask=0077`.

The `.snapshots` subvolumes are created by disko because the NixOS snapper
module writes configurations only; snapper requires a `.snapshots` subvolume
inside each configured subvolume.

### Vault (`p3`)

- LUKS2 → btrfs, mounted at `/data`; disko generates the initrd entry.
- **Locked at boot, unlocked on demand, separate passphrase.** Systemd stage 1
  is the 26.05 default (and required for TPM2 later); `reusePassphrases` is
  inert there. The vault is `noauto` in stage 1 and in stage 2's
  `/etc/crypttab`, and `/data` is a `noauto` mount
  (`modules/system/storage`), so only `cryptroot` prompts at boot. Unlock it
  when needed with `sudo systemctl start systemd-cryptsetup@vault.service &&
  sudo mount /data` (its own passphrase), close it with `sudo umount /data &&
  sudo systemctl stop systemd-cryptsetup@vault.service`. `allowDiscards` is
  deliberately unset: TRIM leaks which blocks are in use, and the vault trades
  SSD hygiene for less metadata leakage.
- **`0700 user:users`.** A fresh btrfs root mounts `0755 root:root`; a tmpfiles
  rule in `modules/hosts/portable/configuration.nix` adjusts the *mounted* root
  after `local-fs`. The mode persists in the filesystem afterwards.
- The vault is the human's; the sandboxed buddies cannot traverse it. `rootbuddy`
  runs as `user`, so it can; the SKILL forbids touching `/data` unless asked,
  and that is policy, not an OS boundary.
- Secret notes live here. The sops-nix age key stays on root
  (`/var/lib/sops-nix/key.txt`, `0600 root`), not in the vault, so activation
  never depends on a vault mount.

## Snapshots and free space

- `services.snapper` for `/home` and `/agents` (not `/`): hourly timeline, 24
  hourly / 7 daily / 4 weekly, no monthly or yearly, count-based retention, no
  qgroups.
- `services.btrfs.autoScrub` is on (weekly) for every host in the shared boot
  layer.
- `nix.settings.min-free` 5 GiB / `max-free` 20 GiB guard the store only; there
  are no per-buddy quotas.

## Accounts

| account | uid | group(s) | home | purpose |
| --- | --- | --- | --- | --- |
| `user` | 1001 | `users`, `wheel`, `networkmanager`, `video`, `render`, `input`, `buddies` | `/home/user` | the human |
| `buddy` | 3000 | `buddies` | `/home/buddy` | one uid for the three sandboxed agents |
| `orcus` | 3001 | `orcus`, `buddies`, `systemd-journal`, `kvm` | `/agents/orcus` | the host/orchestrator agent (OpenCode, unsandboxed) |

The `buddy` account is locked (no password). `machinectl` opens a session as
`buddy` after authenticating *you* (the polkit rule in
`modules/features/buddy`); the account has no `wheel`, `video`, `render` or
`docker` membership, each of which would undo the separation.

The `orcus` account hosts the orchestrator: OpenCode runs there, unsandboxed,
on its own uid. The human launches it with `orcus` (a `machinectl` wrapper in
`modules/features/orcus`, authenticated by the same polkit rule as `buddy`);
inside the session `orcus-run` sets the environment (`HOME`,
`XDG_CONFIG_HOME`, … — orcus's own home, never the shared tree) and execs
this repo's rig entrypoint with cwd `/agents/projects/sunflake`. The account
has what its work needs and nothing of the human session: `systemd-journal`
for `journalctl`, `kvm` for VM tests, `buddies` for the shared workspace and
project checkouts — but no `wheel`, no password (unreachable over ssh), no
human keyring, ssh or display session. Its home is `/agents/orcus` (0700);
the legacy `/agents/orcus/ricebuddy` tree is its old state, kept for phase 2.
Its credentials are its own: `gh auth login` once as orcus, a git identity,
and a Nix token at `/agents/orcus/.config/nix/nix.conf` (0600) — written by
`sunflake-auth` (run as the human) or by hand from `gh auth token`.

`rootbuddy` is not an account: it is a system command that runs as `user` (see
`modules/features/rootbuddy`). It exists for the user-session work the
sandboxed buddies cannot reach, and its privileged path is human-approved sudo.

On `portable`, the `user` and `root` password hashes are supplied by sops-nix
from `secrets/portable.yaml`; `users.mutableUsers = false`, so `passwd` does not
change them. The host age key is at `/var/lib/sops-nix/key.txt` (`0600 root`).

## Workspace (`/agents`, on `@agents`)

```text
/agents/                            0755 root:root
├── orcus/                          0700 orcus:orcus     the host agent's home (uid 3001)
│   └── ricebuddy/                  0700 orcus:orcus     legacy state (pre-/agents/projects layout)
├── notes/                          2775 buddy:buddies   notebuddy + human; secrets go to /data
├── shared/                         2755 root:buddies
│   ├── inbox/                      2755 user:buddies    human → agents, read-only to agents
│   ├── outbox/                     2775 buddy:buddies   agents → human
│   ├── common/                     2775 buddy:buddies   all read-write
│   ├── tmp/                        2775 buddy:buddies   ephemeral
│   ├── troubleshooting/            2775 buddy:buddies   diagnostics hand-off
│   ├── ricebuddy/                  2775 buddy:buddies   per-buddy drop
│   ├── codebuddy/                  2775 buddy:buddies
│   ├── notebuddy/                  2775 buddy:buddies
│   └── README.md                   0644 root:root       human-facing note
├── projects/                       2770 root:buddies    all source checkouts; setgid + default group ACL
│   ├── sunflake/                   2770 buddy:buddies   the host checkout
│   ├── ricebuddy/                  2770 buddy:buddies   the rig's own checkout
│   ├── buddybox/                   2770 buddy:buddies   the sandbox library
│   └── …                           sunflake-installer (ricebuddy), portfolio/yapchat-design/bonsai-appview (codebuddy), notebuddy
└── buddies/
    ├── ricebuddy/                  0750 buddy:buddies
    │   └── home/                   0700 buddy:buddies   sandbox $HOME and state
    ├── codebuddy/…                 same
    └── notebuddy/…                 same, plus a read-write bind of notes/
```

Each buddy's sandbox binds its own projects read-write, every other checkout
under `projects/` read-only (so an agent can inspect another's work without
being able to damage it), `shared/` lanes, and — for `notebuddy` — `notes/`.
No buddy sees another's `buddies/<name>/home/`.

Writable directories get a default group ACL `g:buddies:rwx` so files stay
group-writable despite the umask; `inbox` gets `g:buddies:r-x` and is mounted
read-only in the sandbox. The human joins `buddies` for read-back and the shared
space. The launchers are `<name>` (the `machinectl` wrapper) and
`<name>-sandbox` (the bubblewrap rig); see `modules/features/buddy` and
`modules/features/ricebuddy`. `rootbuddy` is a separate user-space command in
`modules/features/rootbuddy`, not another sandbox launcher.

## Isolation

The boundary is **identity**: the agents run as `buddy` (uid 3000), the human as
`user` (uid 1001). Bubblewrap decides what each rig can *see* by bind-mounting
only the paths it needs: no host `$HOME`, no `sudo`/`su`/`doas`, the session bus
and user systemd socket masked, no git credentials, no OpenCode credentials,
`/nix/store` read-only.
Builds go through the host Nix daemon.

One uid hosts all three agents, so per-agent isolation is bind selection, not a
kernel boundary: two rigs on the same uid can signal each other and share
`/run/user/3000`. That is deliberate — the threat is agent versus human, not
agent versus agent.

`rootbuddy` is the deliberate exception: it runs as `user`, unsandboxed, for
the recovery tasks the sandboxed buddies cannot reach (the user systemd
manager, the compositor, `~/.config`, app data). It is not an isolation
boundary. Its root path is a human-approved `sudo` password prompt; its file
recovery is the pre-session `/home` and `/agents` snapper snapshots. The launch is
also a password prompt into a resource-limited system scope with a
default-deny network filter: only a user-level domain-allowlisting proxy on
loopback is reachable, and the allowlist is root-owned at
`/etc/rootbuddy/proxy.allow`. The scope also gets a filtered session bus:
user systemd uses its private socket and notifications are allowed, but Secret
Service and the broad desktop portal are not on the bus; the real bus plus the
GNOME keyring control/files are hidden inside the scope. Same-uid `/proc`, user
services, compositor/portal launches and the human no-scope path still bypass
it. It covers GNOME Keyring, not file-based secrets: `~/.ssh`, `~/.gnupg`,
Nix/gh/git credentials, browser profiles and host OpenCode state remain
readable. This is accident reduction, not a boundary: the Nix daemon, the
browser/user services, the model provider and allowed domains are outside it.
The rest is the SKILL policy.

## Install

[`install.md`](install.md): pre-flight, the installer ISO, disko, `nixos-install`,
first boot, and the post-install steps. `_disko.nix` carries the `_` prefix so
import-tree does not treat it as a flake-parts module; it is imported by
`modules/hosts/portable/configuration.nix`.

## References

- `disko`: <https://github.com/nix-community/disko>
- NixOS btrfs scrub: `services.btrfs.autoScrub`
- `btrfs-subvolume(8)`, `btrfs-scrub(8)`, `snapper(8)`
