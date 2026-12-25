# Installing sunflake on a machine

The runbook for a first install of this tree. It assumes the machine is already
in hand and that its disk may be wiped: `disko` destroys the target disk.

- **Target here:** `portable` (LG Gram, `nvme0n1`, ~953.9 GiB).
- **Installer:** its own repository,
  [`ineptalchemist/sunflake-installer`](https://github.com/ineptalchemist/sunflake-installer),
  which carries this flake as an input; build the ISO from there (below), and
  host changes here reach it through `nix flake update sunflake` in that repo.
- **Automatic path:** `sunflake-install`, the terminal UI on the ISO, installs
  `tower-amd` first (or `tower-nvidia`) from these same steps (next section).
  The sections after it are the manual path, for `portable` and for picking up
  a stopped install.
- **Storage reference:** [`partitioning.md`](partitioning.md).
- **Design and decisions:** the installer's design lives in the installer
  repo's `plan/` directory; [`../plan/README.md`](../plan/README.md) indexes
  this tree's notes; [`partitioning.md`](partitioning.md) is the storage
  reference.

The ISO is a minimal live system. It carries this repository at `/iso/sunflake`
and the five flake inputs at `/iso/repos/*`, plus `disko`. It does **not**
carry a pre-built system: the install is a normal `nixos-install --flake`,
built from the sources on the stick, with the network supplying the public
packages.

## Build the ISO

The ISO is built from the installer repo, not from this tree. Clone it and
build there:

```sh
git clone https://github.com/ineptalchemist/sunflake-installer
cd sunflake-installer
nix build .#installerIso
ls -lh result/iso/*.iso
sha256sum result/iso/*.iso
```

or, without a clone: `nix build github:ineptalchemist/sunflake-installer#installerIso`.

The ISO carries the *locked* sunflake tree (`inputs.sunflake.outPath`), so
sunflake changes reach the stick only after they are committed and pushed and
`nix flake update sunflake` has run in the installer repo. Write it to a
USB with `dd` (section 2 below). Test-boot it once.

## Automatic install (`tower-amd`, `tower-amd-plain` or `tower-nvidia`)

The ISO starts `sunflake-install` on tty1: a terminal UI that runs the steps
in sections 3 and 4 below for you. It needs a network, because the system is
built on the machine from the sources on the stick. The design and its
decisions live in the installer repo's `plan/` directory
(`plan/sunflake-installer-v4-plan.md`, building on the v3 plan).

Before writing the USB stick, run the installer's smoke test (in the installer
repo checkout). It boots the ISO in QEMU and exercises the installer without
installing anything:

```sh
nix build .#installerTests.smoke
```

It needs KVM, so it is not part of the installer repo's `nix flake check`.
`nix build .#installerTests.luks` goes further and installs encrypted
`tower-amd` onto a blank virtual disk; it downloads the system and base desktop
closure inside the VM and is slow (needs the network outside the sandbox).
`nix build .#installerTests.e2ePlain` does the same for the unencrypted
`tower-amd-plain` host, with no passphrase prompts.

1. **Boot the stick** (UEFI, Secure Boot off). The installer starts on tty1.
   Ctrl-Alt-F2 opens a root shell at any time; leaving the installer also
   leaves a root shell on tty1.
2. **Connect the network on the first screen.** Use "Open nmtui" there, or a
   shell (`nmcli device wifi connect …`). "Continue" is available only once
   `cache.nixos.org` answers.
3. **Answer the questions:** the host (`tower-amd` is the first choice,
   `tower-nvidia` for the NVIDIA machine, or `tower-amd-plain` for the
   unencrypted debug host), the target disk, `WIPE /dev/<disk>` to confirm, a
   passphrase for each LUKS device (`cryptroot`, then `vault`; both are
   collected here, though only `cryptroot` prompts at boot; skipped for
   `tower-amd-plain`), and the `root` and `user` passwords. Nothing is written
   until the last screen.
4. **Let it run.** It partitions with disko, regenerates the selected host's hardware
   configuration on the machine, installs from the stick (the flake inputs
   by path, so no token is needed), stages the two passwords for the first
   boot, builds the host's base desktop Home Manager generation
   (`homeConfigurations."user@<host>-desktop"`) into the target store, stages
   it for the first-boot activation service, and copies this repository to
   `~/Projects/sunflake`. Only this desktop profile is prebuilt; the heavier
   app and agent suite (`user@<host>`) is left for a later `rebuild home`.
5. **Reboot and remove the stick.** Enter the LUKS passphrase for
   `cryptroot` when asked (none for `tower-amd-plain`; `vault` does not prompt
   at boot), then log in at SDDM as `user` with the password from step 3. The
   first boot applies both passwords and activates the prebuilt base desktop
   environment before SDDM starts, so Hyprland + Caelestia and the everyday
   desktop utilities are ready at that first login — the desktop needs no
   network or `rebuild home`. Set up the GitHub token and `gh auth login`
   (below), then run `rebuild home` when you want the full profile's browser,
   editors, office/media apps and agent stack (Hermes, Albedo, Bonsai, Cognee).
   If the home activation fails, SDDM stays stopped; the error is in
   `/var/lib/sunflake/home-activation.log` and `journalctl -u
   sunflake-firstboot-home`.

   **On a multi-disk machine, check the firmware boot order.** The install
   writes its own ESP and adds a UEFI entry for it, but it does not move that
   entry ahead of an existing installed disk. The firmware can keep booting
   the old system silently. Pick the new disk's `Linux Boot Manager` entry in
   the firmware boot menu, or reorder `BootOrder` with `efibootmgr`; verify the
   entry's `HD(1,GPT,<uuid>...)` matches the new ESP. The per-host partition
   labels isolate `/boot`, `/`, and LUKS between installs, but they do not
   choose the boot disk.

If it stops, the full output is in `/run/sunflake/install.log` on the live
system. The manual steps below pick up from wherever it stopped: if disko
already ran, start at `nixos-install` with `/mnt` still mounted.

What it does not do: restore a sops host key (`portable` is not offered yet;
use the manual path), or place the GitHub token.

## 1. Pre-flight, on the running system

Do these while the old system still boots. Several are unrecoverable after the
wipe.

1. **Back up what is not in Git.** At minimum `~/.ssh`, GPG keys and the login
   keyring, the browser profile, `gh` auth, the sops age keys (the host key at
   `/var/lib/sops-nix/key.txt` and the admin key at
   `~/.config/sops/age/keys.txt`), and anything under the home directory that is
   not in a repository. The list of things this repository deliberately does
   not contain is in [`../plan/README.md`](../plan/README.md).
2. **Confirm the disk.** `lsblk -o NAME,SIZE,TYPE,MODEL` — the target must be
   `nvme0n1` at ~953.9 GiB, and the USB must be a different device. `_disko.nix`
   hardcodes `/dev/nvme0n1`.
3. **Confirm the hardware config is current.** The committed
   `modules/hosts/portable/_hardware-configuration.nix` is stripped: disko owns
   `fileSystems`, the LUKS entries and swap; the file keeps the initrd modules,
   the CPU microcode and the platform. Check those against the machine:
   ```sh
   sudo nixos-generate-config --show-hardware-config > /tmp/hw.nix
   ```
   Compare the `boot.initrd.availableKernelModules`, `boot.kernelModules`,
   `hardware.cpu.intel.updateMicrocode` and `nixpkgs.hostPlatform` entries with
   the committed file. **Do not copy `fileSystems`, `swapDevices` or
   `boot.initrd.luks.devices`** — disko owns those entries and replaces them.
   If a non-storage fact differs, update the stripped file, commit and push,
   then run `nix flake update sunflake` in the installer repo and rebuild the
   ISO there.
4. **Decide the two passphrases.** The root LUKS device (`cryptroot`) and the
   vault (`vault`) are independent: enter each separately at disko time. Only
   `cryptroot` prompts at boot; the vault stays locked until it is unlocked on
   demand (see step 6 in section 4). Use different passphrases. There is no
   recovery key yet. Keep them off the USB.
5. **Firmware.** Secure Boot **off** — the installer ISO and the installed
   systemd-boot are both unsigned, so the firmware refuses to boot them while
   Secure Boot is enabled. This tree ships no Lanzaboote (removed 2026-10-26);
   the module remains under `modules/features/secureboot/` if it is ever wanted
   back. Also no Intel RST/RAID, and the ESP is 1 GiB.
6. **Checks on the tree.** The ISO carries the *locked* sunflake tree, so
   everything below must be committed and pushed before the installer repo can
   pick it up (`nix flake update sunflake` there). In this tree, run:
   ```sh
   nix fmt -- --ci
   nix flake check
   nix build .#nixosConfigurations.portable.config.system.build.toplevel
   nix build .#homeConfigurations."user@portable-desktop".activationPackage
   nix build .#homeConfigurations."user@portable".activationPackage
   ```
   The home builds are separate from the install and are the only ones that
   compile Caelestia/Quickshell; they check both the installer's base desktop
   profile and the full `rebuild home` profile.

## 2. Build and write the USB

In the installer repo checkout (see "Build the ISO" above):

```sh
nix build .#installerIso
ls -l result/iso/*.iso          # live system + sources; no target closure
sha256sum result/iso/*.iso

# Confirm the target device first; this overwrites the whole stick.
lsblk
sudo dd if=result/iso/*.iso of=/dev/sdX bs=4M status=progress conv=fsync
```

The ISO is hybrid (UEFI and BIOS). Test-boot it **before** wiping anything:
the live system should show `/iso/sunflake` and `/iso/repos/{buddybox,ricebuddy,codebuddy,notebuddy,rootbuddy}`.

## 3. Install

1. Boot the stick (UEFI, Secure Boot off), connect the network with `nmtui`,
   and confirm the target with `lsblk`.
2. Destroy and format the target with disko:
   ```sh
   sudo disko --mode destroy,format,mount \
     /iso/sunflake/modules/hosts/portable/_disko.nix
   ```
   (`--mode disko` is the old alias.) It wipes the whole NVMe and prompts for
   each LUKS passphrase.
3. Do **not** run `nixos-generate-config --root /mnt` on the installer: the
   hardware config in the tree is the machine's, and regenerating it re-adds
   the old `fileSystems` and LUKS UUIDs that disko owns. The pre-flight check
   is where a hardware change is caught.
4. Install. The flake inputs are path overrides from the stick, so no GitHub
   token is needed:
   ```sh
   sudo nixos-install --flake /iso/sunflake#portable --no-write-lock-file \
     --override-input buddybox path:/iso/repos/buddybox \
     --override-input ricebuddy path:/iso/repos/ricebuddy \
     --override-input codebuddy path:/iso/repos/codebuddy \
     --override-input notebuddy path:/iso/repos/notebuddy \
     --override-input rootbuddy path:/iso/repos/rootbuddy
   ```
   `--no-write-lock-file` is required: the ISO is read-only. The install prompts
   for the **root account** password (not a LUKS passphrase); `user` is still
   locked at this point. On `portable`, both hashes are supplied by sops-nix at
   first activation, so the install-time root password is replaced then.
5. While `/mnt` is still mounted, copy the repository into the target. The
   installer's `/iso` mount does not exist after the reboot, so this is the
   moment:
   ```sh
   sudo mkdir -p /mnt/home/user/Projects
   sudo cp -r /iso/sunflake /mnt/home/user/Projects/sunflake
   sudo chmod -R u+w /mnt/home/user/Projects/sunflake
   sudo chown -R 1001:100 /mnt/home/user/Projects
   ```
   The store modes are read-only; `chmod` makes the copy editable. `1001` is
   `user`'s pinned uid and `100` is the `users` gid.
6. Restore the host's sops age key into the target. `setupSecretsForUsers` runs
   before the accounts are created on first boot; without this key, activation
   cannot decrypt `secrets/portable.yaml`:
   ```sh
   sudo install -d -m 0700 -o root -g root /mnt/var/lib/sops-nix
   sudo install -m 0600 -o root -g root /path/to/backed-up-key.txt \
     /mnt/var/lib/sops-nix/key.txt
   ```
   The public half must be one of the recipients in `.sops.yaml`. This key is
   not on the ISO and not in the repository; without the offline backup a
   reinstall cannot unlock the account passwords.

## 4. First boot

1. Boot the installed system. SDDM takes VT1; Ctrl-Alt-F2 is a console. On an
   automatic tower install, the first boot has already applied the installer
   passwords and activated the prebuilt base desktop Home Manager generation
   (`user@<host>-desktop`), so log in at SDDM as `user` with the password from
   the installer; Hyprland + Caelestia and the everyday desktop utilities are
   ready immediately. The full app/agent suite is not installed yet — run
   `rebuild home` later (step 5) to switch to it. If the home activation
   failed, SDDM stays stopped: switch to a console and read
   `/var/lib/sunflake/home-activation.log` and `journalctl -u
   sunflake-firstboot-home`. On `portable`, sops-nix has already
   applied the `user` and `root` hashes from `secrets/portable.yaml` during
   activation; log in with those passwords, not the install-time root password.
   Do **not** run `passwd user`: `users.mutableUsers = false` makes the
   encrypted file the source of truth and the next activation would overwrite
   it. On a manual tower install (or `server`, which does not import the sops
   module yet), log in as `root` with the install-time password and run:
   ```sh
   passwd user
   ```
2. The repository is already at `~/Projects/sunflake` from step 3.5. If it is
   missing, mount the stick and copy it:
   ```sh
   sudo mkdir -p /mnt
   mount -t iso9660 -o ro /dev/disk/by-label/sunflake-installer /mnt
   mkdir -p /home/user/Projects
   cp -r /mnt/sunflake /home/user/Projects/sunflake
   chmod -R u+w /home/user/Projects/sunflake
   chown -R user:users /home/user/Projects
   ```
3. Give Nix a GitHub token for the flake inputs. `buddybox`, `ricebuddy`,
   `codebuddy`, `notebuddy` and `rootbuddy` are public now, but an
   `access-tokens` entry avoids GitHub's unauthenticated rate limits for them. Create a **fine-grained PAT** scoped to the
   six repositories (the five inputs plus `sunflake`), **Contents: read-only**,
   with a 365-day expiry, and write it to both files Nix reads — the home switch
   reads `user`'s, a `sudo nixos-rebuild` reads root's:
   ```sh
   # bootstrap: the flake must evaluate before `sunflake-auth` is installed
   sudo install -d -m 700 /root/.config/nix
   printf 'access-tokens = github.com=%s\n' '<PAT>' | sudo tee /root/.config/nix/nix.conf >/dev/null
   sudo chmod 600 /root/.config/nix/nix.conf
   install -d -m 700 ~/.config/nix
   printf 'access-tokens = github.com=%s\n' '<PAT>' > ~/.config/nix/nix.conf
   chmod 600 ~/.config/nix/nix.conf
   ```
   After the first switch installs `sunflake-auth`, run it once with the PAT to
   store it in `secrets/portable.yaml` (encrypted) and rewrite both files:
   ```sh
   GITHUB_NIX_TOKEN=<PAT> sunflake-auth
   ```
   This replaces the old manual copy. Keep the token out of `/etc/nix/nix.conf`:
   it is world-readable and the `buddy` uid can read it, so the two 0600 files
   above are used instead. `sunflake-auth` is also the repair command — rerun it
   with no argument when a rebuild cannot fetch an input (a rotated `gh`
   token or an expired PAT), and with `GITHUB_NIX_TOKEN` when the PAT is
   reissued. It keeps `gh`/git and both nix.conf files in sync.
4. Authenticate `gh` and give git its identity. The token goes to the login
   keyring, not to a file; the credential helper `gh` writes lands in
   `~/.gitconfig`, which is user state and is not in this repository:
   ```sh
   gh auth login
   git config --global user.name  "…"
   git config --global user.email "…"
   gh auth setup-git
   ```
   This works because `/etc/gitconfig` (declared in `modules/features/git`)
   holds the system-wide pager settings, leaving the user layer a normal
   writable file. If `~/.config/git/config` is a symlink into `/nix/store`,
   `programs.git` has come back into a home config and the helper write fails
   with "Read-only file system".
5. Switch the home config to the full profile (`user@<host>`) when you want the
   optional app/agent suite, and for later changes. The automatic tower install
   already activated the prebuilt base desktop generation (`user@<host>-desktop`)
   on first boot; `rebuild home` builds the heavier full closure (browser,
   editors, office/media apps, Hermes, Albedo, Bonsai, Cognee) and takes a
   while. It is also required on the manual path, where no prebuilt home
   generation was staged.
   ```sh
   rebuild home
   ```
   If Home Manager reports an existing `~/.config/fish/config.fish`, the wrapper
   passes `-b backup`, so the old file is kept as `config.fish.backup` and the
   switch proceeds. A fresh home should not have one; if it does, something
   (often `fish_config`) wrote it.
6. Unlock the vault and check its mode and the snapshots. Only `cryptroot`
   prompted at boot, so `/data` is not mounted yet:
   ```sh
   sudo systemctl start systemd-cryptsetup@vault.service   # asks for vault's passphrase
   sudo mount /data
   stat -c '%a %U:%G' /data          # expect 700 user users
   sudo snapper -c home list
   sudo snapper -c agents list
   ```
   If `/data` is still `755 root:root`, the tmpfiles rule did not run; fix it
   with `chown user:users /data && chmod 700 /data` and investigate. (The group
   is `users`, gid 100 — `user:user` fails because no `user` group exists.)
   Close the vault again when done: `sudo umount /data && sudo systemctl stop
   systemd-cryptsetup@vault.service`.
7. After `rebuild home` (or any later home switch), log out and back in at
   SDDM, choosing **Hyprland (uwsm-managed)**.

## 5. Post-install

- **Firmware and disk health.** `sudo fwupdmgr get-devices` lists what LVFS
  can update; `sudo fwupdmgr refresh` and then `sudo fwupdmgr update` apply a
  release when you have read its notes. `sudo smartctl -a /dev/nvme0n1` and
  `sudo nvme smart-log /dev/nvme0n1` cover the disk.
- **VA-API on `portable`.** `LIBVA_DRIVER_NAME=iHD vainfo` should name the iHD
  driver and list the decode profiles. If it does not, the iGPU is older than
  Broadwell and wants `intel-vaapi-driver` instead.
- **Flatpak updates.** `systemctl --user list-timers flatpak-autoupdate` should
  show the user timer; the system timer is
  `systemctl list-timers flatpak-autoupdate`.
- **Backups.** Start with `pika-backup` on an external disk, or follow
  [`backup.md`](backup.md) to wire a scheduled `restic` target. A backup that
  has never been restored from is not yet a backup.
- **LUKS header backups** to an external medium (not the same disk):
  `cryptsetup luksHeaderBackup /dev/nvme0n1p2 --header-backup-file cryptroot.img`
  and the same for `/dev/nvme0n1p3` (`vault.img`). The passphrase is still the
  key; the header backup protects against corruption, not a forgotten phrase.
- **sops age key backups** to an external medium: the host key at
  `/var/lib/sops-nix/key.txt` and the admin key at
  `~/.config/sops/age/keys.txt`. Without the host key a reinstall cannot decrypt
  `secrets/portable.yaml`; without the admin key you cannot edit it.
- Remove `/etc/nixos` if the installer created one; a plain `nixos-rebuild
  switch` must not become the source of truth.
- Secure Boot is **not** part of the `portable` configuration: plain
  systemd-boot is used, and Secure Boot must stay off in the firmware. The
  Lanzaboote module and the `sunflake-secureboot` TPM2 helper still live under
  `modules/features/secureboot/` and can be restored by adding
  `self.nixosModules.secureboot` to `modules/hosts/portable/default.nix` — that
  path is untested on this layout and was removed because it blocked recovery.
  sops-nix now manages `portable`'s account passwords; the towers and `server` are
  not wired yet, and the GitHub token remains manual.
- **Adding another host to sops.** Generate its own host age key, add the public
  key to `.sops.yaml`, create or update its `secrets/<host>.yaml`, run
  `sops updatekeys` on the files it needs, then import
  `self.nixosModules.sops` in that host and set `sops.defaultSopsFile`. Do not
  reuse `portable`'s key.
- Migrate and curate the notes, seed the buddy clones. `rootbuddy` is wired as
  the user-space command on `portable`; its first launch asks for the launch
  password, snapshots `/home` and `/agents`, and starts behind the allowlisting
  proxy. It opens in `/home/user`; the sunflake checkout is a `cd` away. A
  failed snapshot aborts the launch; `ROOTBUDDY_NO_SNAPSHOT=1` skips
  the check only if you deliberately want a session without a recovery point.
  Log in to OpenCode inside `~/.local/share/rootbuddy`; blocked domains are in
  `/etc/rootbuddy/proxy.allow` (edit with sudo). The rootbuddy scope has a
  filtered session bus: `systemctl --user` uses its private socket and
  notifications work, but GNOME Keyring/Secret Service and the broad desktop
  portal are not available. Password managers launched inside rootbuddy may
  lose keyring-backed unlock; launch them normally outside, or use their master
  password. The filter covers GNOME Keyring, not file-based credentials such as
  `~/.ssh`, `~/.gnupg`, Nix/gh/git tokens or browser profiles. The two proxies
  stop when the last rootbuddy session exits.

## Migrate existing `disk-main-*` labels

Older installs have the shared GPT labels `disk-main-ESP`,
`disk-main-cryptroot`, `disk-main-root` and `disk-main-vault`. A manual
UUID-pinned `/etc/fstab` is **not** a substitute for relabeling: NixOS manages
`/etc/fstab` through `/etc/static/fstab` and rewrites it on activation, and a
new generation's initrd also locates root, `/nix`, `/home`, `/agents`,
`cryptroot` and `vault` by the labels below. After switching to the new
configuration without relabeling, the initrd cannot unlock/mount the root
pool even if the current system appears fine.

| Host | Old GPT label | New GPT label |
| --- | --- | --- |
| `tower-amd` | `disk-main-ESP` | `sunflake-tower-amd-esp` |
| `tower-amd` | `disk-main-cryptroot` | `sunflake-tower-amd-cryptroot` |
| `tower-amd` | `disk-main-vault` | `sunflake-tower-amd-vault` |
| `tower-amd-plain` | `disk-main-ESP` | `sunflake-tower-amd-plain-esp` |
| `tower-amd-plain` | `disk-main-root` | `sunflake-tower-amd-plain-root` |
| `tower-nvidia` | `disk-main-ESP` | `sunflake-tower-nvidia-esp` |
| `tower-nvidia` | `disk-main-cryptroot` | `sunflake-tower-nvidia-cryptroot` |
| `tower-nvidia` | `disk-main-vault` | `sunflake-tower-nvidia-vault` |
| `portable` | `disk-main-ESP` | `sunflake-portable-esp` |
| `portable` | `disk-main-cryptroot` | `sunflake-portable-cryptroot` |
| `portable` | `disk-main-vault` | `sunflake-portable-vault` |

Safe order for an existing install:

1. From the running fixed tree, build and register the **new generation**
   without switching the live system: `sudo nixos-rebuild boot --flake
   ~/Projects/sunflake#<host>`. This writes a boot entry whose initrd and
   `/etc` use the new labels.
2. Boot the installer USB (so the target disk is not in use). Verify the disk
   by serial/WWN, then change the GPT names on that disk, replacing the path
   with its `/dev/disk/by-id/...` link:
   ```sh
   # tower-amd, three partitions:
   sudo sgdisk -c 1:sunflake-tower-amd-esp \
               -c 2:sunflake-tower-amd-cryptroot \
               -c 3:sunflake-tower-amd-vault \
               /dev/disk/by-id/ata-ST2000DM008-2FR102_ZFL22EVQ
   # tower-amd-plain, two partitions:
   sudo sgdisk -c 1:sunflake-tower-amd-plain-esp \
               -c 2:sunflake-tower-amd-plain-root \
               /dev/disk/by-id/...
   sudo partprobe /dev/disk/by-id/...
   sudo udevadm settle
   ls -l /dev/disk/by-partlabel/sunflake-<host>-*
   ```
   For `tower-nvidia`/`portable`, use the three partition names from the
   table above (`1` ESP, `2` cryptroot, `3` vault).
3. Reboot the target disk into the **new** generation (the default you
   registered in step 1). Do not select the old generation after relabeling:
   its initrd still looks for `disk-main-*` and cannot boot. If anything goes
   wrong, boot the installer USB and repair/roll back from there.

## Traps

- **The ISO carries the locked sunflake tree, not a working copy.**
  `/iso/sunflake` is `inputs.sunflake.outPath` from the installer repo's
  `flake.lock`: sunflake changes reach the stick only after they are committed,
  pushed, and picked up with `nix flake update sunflake` in the installer repo.
  (The old tracked-tree trap — commit before building — now lives in that repo,
  where it applies to the installer repo's own payload.)
- **Copy the repo before the first reboot.** The installer's `/iso` mount is
  gone after the reboot; the runbook copies the tree into `/mnt` while it is
  still mounted. The copy is read-only until `chmod -R u+w`, and it is not a
  git checkout. Clone or `git init` later if history matters.
- **The sops host key must be in the target before first boot.**
  `setupSecretsForUsers` runs before accounts are created; without
  `/var/lib/sops-nix/key.txt`, activation cannot decrypt the password hashes.
  The key is not on the ISO and not in the repo — restore it from the offline
  backup while `/mnt` is still mounted.
- **The token is a secret.** Keep it in the 0600 `user` and root nix.conf files,
  never in `/etc/nix/nix.conf`, and never on the USB. It is a fine-grained PAT
  (`Contents: read-only` on the six repositories; the five inputs are public
  now), so a leak can read them but
  not write anything; rerun `sunflake-auth` when it is rotated or reissued.
- **Two LUKS passphrases, one root password, one user password, plus the sops
  age keys.** They are different things. On `portable` the two account passwords
  come from `secrets/portable.yaml` and the install-time root password is
  replaced at first activation; the age keys must be backed up outside the disk.
- **The install needs network.** The ISO carries the tree and the flake
  inputs, not a pre-built system; `nixos-install --flake` evaluates the flake
  and substitutes from cache.nixos.org.
- **The USB is sensitive:** it contains the five input repositories (public
  now; no credentials).
  Wipe it or store it accordingly after the install.
- **Partition labels are per-host now.** Fresh installs use labels such as
  `sunflake-tower-amd-esp` instead of the old shared `disk-main-*` names, so
  `/dev/disk/by-partlabel` cannot alias to another host's installed disk. The
  uniqueness is per host, not per disk instance: two installs of the same host
  (a cloned disk, or a reinstall done while the old disk was detached) still
  collide if attached together. The installer preflight only sees disks
  attached when it runs, and invoking `disko` directly bypasses that preflight.
  Existing installs still carrying `disk-main-*` labels must be relabeled before
  booting a generation built from this tree — see "Migrate existing
  `disk-main-*` labels" below.
- **The installer does not set firmware boot priority.** With another installed
  disk still attached, the new UEFI entry is appended to `BootOrder` rather
  than made first. Select the new entry at boot or reorder `BootOrder` with
  `efibootmgr`; the per-host labels keep the systems from sharing `/boot`,
  `/`, or LUKS data, but they do not select the boot disk.
- **Quickshell comes from GitHub, not `git.outfoxxed.me`.** Upstream
  `caelestia` still points its `quickshell` input at a forge that now returns
  401 and makes git prompt for a username. The root flake overrides it to
  `github:outfoxxed/quickshell` and restates `inputs.nixpkgs.follows`; keep both
  when updating either input. The locked revision and narHash are unchanged.

## Validation record (2026-12-25)

The per-host labels and installer were verified together with sunflake
`d13e1de` and installer `5571528`. The tested ISO SHA-256 was
`4560529a998982ad87acb3fb2d611c9240380f29502a9f6e728ffdae37c2ae92`.
`installerTests.luks` passed end to end (install, label checks inside the
installed system, wrong-then-right cryptroot prompt, no vault prompt or
`/data` at boot, on-demand vault unlock/mount/close, first-boot desktop
activation, second boot, no leaked secrets), and an attended manual run on
`ZFL22EVQ` (`tower-amd`) completed successfully (user-confirmed). The fresh
install has the new labels; older `disk-main-*` installs still need the
migration above. Open follow-ups are merging the feature branches into
`main`, adding tested offline LUKS recovery keys/header-backup guidance, and
bumping the installer's locked sunflake input after `main` moves.
