# Installing sunflake on a machine

The runbook for a first install of this tree. It assumes the machine is already
in hand and that its disk may be wiped: `disko` destroys the target disk.

- **Target here:** `portable` (LG Gram, `nvme0n1`, ~953.9 GiB).
- **Installer:** built from this repo: `nix build .#installerIso`.
- **Storage reference:** [`partitioning.md`](partitioning.md).
- **Design and decisions:** `~/.opencode/plan/sunflake-reinstall-2026-10-23.md`
  and Basic Memory `[[sunflake agent boundary and reinstall plan]]`.

The ISO carries this repository, the five private flake inputs, the **complete
`portable` system closure** and the **pre-built home generation**. The
`sunflake-install` service starts on tty1 and runs `nixos-install --system`
against that pre-built closure, so the install itself needs no network and no
flake evaluation. Only the first `rebuild home` (and future rebuilds) use the
network.

## Automatic install (the default)

1. Build the ISO (this is the large one, several GB):
   ```sh
   nix build .#installerIso
   ls -lh result/iso/*.iso
   sha256sum result/iso/*.iso
   ```
   Commit or `git add -A` first: the ISO embeds the *tracked* tree.
2. Write it to a USB with `dd`, as in section 2 below. Test-boot it once.
3. In firmware, turn Secure Boot off and leave the firmware in **setup mode**
   (Security → Secure Boot Configuration → reset/delete the platform key). The
   installer ISO is unsigned; setup mode is also what the installed system needs
   for Lanzaboote to enroll its own keys on first boot.
4. Boot the stick. `sunflake-install` starts on tty1. It asks for:
   - the target disk (typed twice; the installer USB is excluded by label),
   - acknowledgement of the generated-secret receipt,
   - an optional GitHub token for the private inputs.
5. It runs `disko`, installs the pre-built system (prompting once for the
   **root** password), stages the `user` password as a hash for first boot,
   copies the pre-built home generation and the repository, and powers off.
6. On first boot the `sunflake-firstboot-passwords` service applies the `user`
   password after activation and before SDDM, then deletes the hash file.
   Secure Boot also finishes: Lanzaboote generates and stages its keys, reboots,
   and systemd-boot enrolls them. Then run:
   ```sh
   sudo sunflake-secureboot        # TPM2 PCR 7 for the root volume
   sudo sunflake-secureboot --vault # optional: also the vault
   rebuild home
   ```

The manual runbook below remains the recovery path (and the only path if the
automatic script fails).


## 1. Pre-flight, on the running system

Do these while the old system still boots. Several are unrecoverable after the
wipe.

1. **Back up what is not in Git.** At minimum `~/.ssh`, GPG keys and the login
   keyring, the browser profile, `gh` auth, and anything under the home
   directory that is not in a repository. The list of things this repository
   deliberately does not contain is in [`../plan/README.md`](../plan/README.md).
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
   `boot.initrd.luks.devices`** — they describe the old ext4 layout and disko
   replaces them. If a non-storage fact differs, update the stripped file,
   commit, and rebuild the ISO.
4. **Decide the two passphrases.** The root LUKS device (`cryptroot`) and the
   vault (`vault`) are independent: enter each separately at disko time, and
   the vault asks again on every boot. Use different passphrases. There is no
   recovery key yet. Keep them off the USB.
5. **Firmware.** Secure Boot off and left in **setup mode** (the installer ISO
   is unsigned; the installed system's Lanzaboote enrolls its own keys on first
   boot), no Intel RST/RAID, and the ESP is 1 GiB. Set a BIOS supervisor
   password before enabling Secure Boot, or it can simply be switched off again.
6. **Checks on the tree.** The ISO embeds `self.outPath`, which is the
   *tracked* tree; commit or `git add -A` before building. Then:
   ```sh
   nix fmt -- --ci
   nix flake check
   nix build .#nixosConfigurations.portable.config.system.build.toplevel
   nix build .#homeConfigurations."user@portable".activationPackage
   ```
   The last one is separate from the install and is the only one that compiles
   Caelestia/Quickshell; it is also the check that the home config still builds.

## 2. Build and write the USB

```sh
nix build .#installerIso
ls -l result/iso/*.iso          # several GB: carries the target closure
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
4. Install. The private inputs are path overrides from the stick, so no GitHub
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
   locked at this point.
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

## 4. First boot

1. Boot the installed system. SDDM takes VT1; Ctrl-Alt-F2 is a console. Log in
   as `root` with the password `nixos-install` set, then set the account
   password:
   ```sh
   passwd user
   ```
   This is only needed on the manual path: the automatic installer stages a
   hash that `sunflake-firstboot-passwords` applies, and on this path that file
   does not exist.
2. The repository is already at `~/Projects/sunflake` from step 3.5. If it is
   missing, mount the stick and copy it:
   ```sh
   sudo mkdir -p /mnt
   mount -t iso9660 -o ro /dev/disk/by-label/sunflake-installer /mnt
   mkdir -p /home/user/Projects
   cp -r /mnt/sunflake /home/user/Projects/sunflake
   chmod -R u+w /home/user/Projects/sunflake
   chown -R user:user /home/user/Projects
   ```
3. Put the GitHub token where only `user` can read it. The private inputs need
   it for the home switch and later system rebuilds:
   ```sh
   # as user
   install -d -m 700 ~/.config/nix
   printf 'access-tokens = github.com=%s\n' '<PAT>' > ~/.config/nix/nix.conf
   chmod 600 ~/.config/nix/nix.conf
   ```
   **Never** put it in `/etc/nix/nix.conf`: that file is world-readable, the
   `buddy` uid can read it, and the token grants GitHub write. For a
   `sudo nixos-rebuild`, root's own `~/.config/nix/nix.conf` is the equivalent
   place; sops-nix is the intended end state.
4. Switch the home config. This is the source build; it takes a while.
   ```sh
   rebuild home
   ```
5. Check the vault mode and the snapshots:
   ```sh
   stat -c '%a %U:%G' /data          # expect 700 user user
   sudo snapper -c home list
   sudo snapper -c srv list
   ```
   If `/data` is still `755 root root`, the tmpfiles rule did not run; fix it
   with `chown user:user /data && chmod 700 /data` and investigate.
6. Log out and back in at SDDM, choosing **Hyprland (uwsm-managed)**.

## 5. Post-install

- **LUKS header backups** to an external medium (not the same disk):
  `cryptsetup luksHeaderBackup /dev/nvme0n1p2 --header-backup-file cryptroot.img`
  and the same for `/dev/nvme0n1p3` (`vault.img`). The passphrase is still the
  key; the header backup protects against corruption, not a forgotten phrase.
- Remove `/etc/nixos` if the installer created one; a plain `nixos-rebuild
  switch` must not become the source of truth.
- Lanzaboote is part of the `portable` configuration now: the installer leaves
  Secure Boot in setup mode, and the first boot generates, stages and enrolls the
  keys (the automatic path described above). TPM2 (PCR 7) is the remaining
  one-time step: `sudo sunflake-secureboot` after `bootctl status` reports
  `Secure Boot: enabled (user)`. Keep the passphrase; re-enroll after a firmware
  update that changes PCR 7. sops-nix is still a post-install task.
- Migrate and curate the notes, seed the buddy clones, and wire `rootbuddy`
  when its account is added.

## Traps

- **The ISO embeds the tracked tree.** An untracked file is silently absent from
  `/iso/sunflake`; `git add -A` or commit before `nix build .#installerIso`.
- **Copy the repo before the first reboot (manual path only).** The automatic
  installer copies it. On the manual path the installer's `/iso` mount is gone
  after the reboot; the runbook copies the tree into `/mnt` while it is still
  mounted. The copy is read-only until `chmod -R u+w`, and it is not a git
  checkout. Clone or `git init` later if history matters.
- **The token is a secret.** Keep it in `user`'s 0600 nix.conf (or root's), never
  in `/etc/nix/nix.conf`, and never on the USB.
- **Two LUKS passphrases, one root password, one user password.** They are four
  different things; the runbook uses each at a different step.
- **The manual path needs network; the automatic path does not.** The ISO
  carries the target closure and home generation, and `nixos-install --system`
  copies them. The manual `nixos-install --flake` path evaluates the flake and
  substitutes from cache.nixos.org.
- **The USB is sensitive:** it contains the private repositories (no credentials).
  Wipe it or store it accordingly after the install.
