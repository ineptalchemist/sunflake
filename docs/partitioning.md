# Disk layout and agent workspace

Status: **proposed, not applied.** Written 2026-10-20, before the `portable`
btrfs reinstall. The sizes and the swap decision are still open; the shape is
the recommendation from the audit.

## Goals

- Reinstall `portable` from this flake, with `/` on LUKS + btrfs.
- Keep agent workspaces in a place that survives an OS reinstall, has a hard
  size ceiling, and can be snapshotted and reset independently of `/`.
- Keep the canonical configuration, the human home, and the keyring outside the
  agents' blast radius.
- Make the layout reproducible: the partition table, subvolumes and mount
  options should be reviewable before anything is formatted.

## Current disk

`nvme0n1`, 953.9 GiB, GPT, UEFI:

| partition | size | current content |
| --- | --- | --- |
| `nvme0n1p1` | 1 GiB | vfat ESP, mounted at `/boot` |
| `nvme0n1p2` | 918.7 GiB | LUKS2 → ext4, mounted at `/` |
| `nvme0n1p3` | 34.2 GiB | LUKS2 swap, currently **inactive** |

About 32 GiB is used. The committed
`modules/hosts/portable/_hardware-configuration.nix` still describes the ext4
root and the old LUKS UUIDs; it must be regenerated for the new layout.

## Proposed layout

Sizes are targets. Adjust them before formatting; the important part is the
partition roles and the subvolume names.

| partition | size | content | mount |
| --- | --- | --- | --- |
| `p1` | 1 GiB | ESP, vfat | `/boot` |
| `p2` | ~700 GiB | LUKS2 → btrfs **root pool** | `/` |
| `p3` | ~200 GiB | LUKS2 → btrfs **agent pool** | `/srv/agents` |
| `p4` | 34 GiB | LUKS2 swap — **optional**, see below | swap |

Root pool (`p2`) subvolumes:

| subvolume | mount | notes |
| --- | --- | --- |
| `@` | `/` | system; snapshotted if snapper is enabled |
| `@home` | `/home` | human home; separate from `/` so a system rollback does not touch it |
| `@nix` | `/nix` | store; kept out of `/` snapshots |
| `@log` | `/var/log` | kept out of `/` snapshots |
| `@snapshots` | `/.snapshots` | snapper/root snapshots, if used |

Agent pool (`p3`) subvolumes:

| subvolume | mount | notes |
| --- | --- | --- |
| `@shared` | `/srv/agents/shared` | human + all buddies; group-writable |
| `@<buddy>` | `/srv/agents/<buddy>` | one per buddy; private, quota'd |
| `@scratch` | `/srv/agents/.scratch` | build artifacts; `nodatacow`, quota'd, auto-cleaned |
| `@snapshots` | `/srv/agents/.snapshots` | read-only workspace snapshots |

### Why a separate agent pool

A separate partition is not a sandbox. Once it is mounted, a process that can
read it can read it. Its value is different:

- it **survives a reinstall of `p2`** (as long as `p3` is not reformatted);
- it has a **hard ceiling**, independent of how much the root pool uses;
- it can be **wiped and recreated** without touching the OS;
- it can use a **separate passphrase or key**, unlocked only for a session.

The per-buddy subvolumes inside it are the modular unit: quota, snapshot,
delete, or recreate one buddy without disturbing the others.

### Mount options

- Root pool: `compress=zstd:3,noatime`
- `/srv/agents`: `compress=zstd:3,noatime,nosuid,nodev`
- `.scratch`: `nodatacow,compress=no,nosuid,nodev`
- ESP: `fmask=0077,dmask=0077`
- Do not use `noexec` on `/srv/agents` if buddies run built binaries or tests
  directly from their workspace. `nosuid,nodev` is the safer default.

`nixos-generate-config` records the mount options that are actually in use, so
mount with these options **before** generating the hardware configuration.

## Agent workspace permissions

```text
/srv/agents                    root:agents        0711
/srv/agents/shared             root:agents        2775 + default ACL g:agents:rwx
/srv/agents/<buddy>            agent-<buddy>      0700
/srv/agents/.scratch           root:agents        2770
/srv/agents/.snapshots         root:root          0700
```

- One system user per buddy (`agent-<buddy>`), no password, nologin, member of
  group `agents`.
- The human joins `agents` for the shared directory. Private workspaces stay
  `0700`; add a read-only ACL for the human if oversight is wanted.
- `umask 002` for the shared directory.
- Quotas:

  ```sh
  btrfs quota enable /srv/agents
  btrfs qgroup limit 50G /srv/agents/<buddy>
  btrfs qgroup limit 20G /srv/agents/.scratch
  ```

- Snapshots before a session (or on a timer), read-only:

  ```sh
  btrfs subvolume snapshot -r /srv/agents/<buddy> \
    /srv/agents/.snapshots/<buddy>-"$(date +%Y%m%dT%H%M%S)"
  ```

- `.scratch` is for build artifacts, not source. `nodatacow` means no
  checksums and no compression on that subvolume; do not put the only copy of
  anything there.

## Install sequence

This is the manual path. `disko` is the alternative if the layout should be
encoded in the flake; see "Open decisions".

1. Boot the installer, connect to the network, disable Secure Boot if needed.
2. Partition `nvme0n1`: ESP, root LUKS, agent LUKS, optional swap LUKS.
3. Create the LUKS containers and open them:

   ```sh
   cryptsetup luksFormat /dev/nvme0n1p2
   cryptsetup open /dev/nvme0n1p2 cryptroot
   cryptsetup luksFormat /dev/nvme0n1p3
   cryptsetup open /dev/nvme0n1p3 cryptagents
   ```

4. Create the filesystems and subvolumes:

   ```sh
   mkfs.btrfs -L nixos /dev/mapper/cryptroot
   mount /dev/mapper/cryptroot /mnt
   btrfs subvolume create /mnt/@{,home,nix,log,snapshots}
   umount /mnt

   mkfs.btrfs -L agents /dev/mapper/cryptagents
   mount /dev/mapper/cryptagents /mnt
   btrfs subvolume create /mnt/@{shared,scratch,snapshots}
   umount /mnt
   ```

5. Mount everything with the final options. Create the buddy subvolumes later,
   when the buddy is created. Mount the ESP at `/mnt/boot` and, if swap is
   kept, activate the swap LUKS device **before** generating the hardware
   config so `swapDevices` is recorded.

6. Generate the hardware configuration **from the installer, against the
   target**:

   ```sh
   sudo nixos-generate-config --root /mnt --show-hardware-config \
     > <repo>/modules/hosts/portable/_hardware-configuration.nix
   ```

   Without `--root /mnt` the command scans the installer environment, not the
   target. Mount every subvolume first or only the mounted ones are recorded.

7. Format, stage and commit the hardware config:

   ```sh
   nix fmt
   git -C <repo> add -A
   git -C <repo> commit -m "feat(portable): regenerate hardware config for btrfs"
   ```

   A flake inside a git working tree is read as the tracked tree; an unstaged
   hardware config is invisible to `nixos-install` and the old ext4 stub is
   used instead.

8. Install. The installer's root Nix does **not** read the human's
   `~/.config/nix/nix.conf`, and `buddybox` (plus each buddy rig) is a private
   flake input, so pass the GitHub token explicitly:

   ```sh
   sudo nixos-install --flake <repo>#portable \
     --option access-tokens github.com=<token>
   ```

9. Set the account password:

   ```sh
   passwd user
   ```

10. After the first boot, delete the installer's `/etc/nixos` again. A plain
    `nixos-rebuild switch` without `--flake` must not become the source of
    truth.

## Post-install configuration to add

These are not in the tree yet; they belong with the btrfs change:

```nix
services.btrfs.autoScrub.enable = true;

# Keep agent builds from filling the disk before the GC timer runs.
nix.settings.min-free = 5 * 1024 * 1024 * 1024;
nix.settings.max-free = 20 * 1024 * 1024 * 1024;
```

`boot.supportedFilesystems` already includes `btrfs`. `btrfs-progs` is already
available through it.

## Open decisions

- **Swap.** The repo currently declares no swap and the README argues against
  it. The disk still has a 34 GiB LUKS swap partition, inactive. Choose one:
  drop `p4` and grow `p2`; keep `p4` as LUKS swap; or use zram. The README
  needs updating either way (it says "no swap" while the partition exists).
- **Separate `p3` vs `@agents` subvolume on the root pool.** The separate
  partition is the recommendation because it survives reinstalls and has a hard
  ceiling. A subvolume is simpler and shares free space, but a root reinstall
  usually destroys it.
- **`disko` vs manual.** Encoding `p1`–`p4`, LUKS and the subvolumes in
  `disko.devices` makes the layout reviewable and repeatable, at the cost of
  another flake input and a destructive tool that needs a VM test first.
- **Snapshot management.** NixOS generations cover the system; they do not
  cover `/home` or `/srv/agents`. Decide whether snapshots are managed by
  `services.snapper`, a `buddy` CLI, or a simple timer.
- **Per-buddy quotas.** 50 GiB per buddy and 20 GiB for scratch are starting
  points, not requirements.
- **Agent runtime.** The disk layout is independent of whether buddies run
  under bwrap, `srt`, `nono`, a NixOS container, or a microVM. The runtime
  choice is covered separately.

## References

- `disko`: <https://github.com/nix-community/disko>
- `microvm.nix`: <https://github.com/microvm-nix/microvm.nix>
- NixOS btrfs scrub: `services.btrfs.autoScrub`
- `btrfs-qgroup(8)`, `btrfs-subvolume(8)`, `btrfs-scrub(8)`
