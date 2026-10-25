# shellcheck shell=bash
# sunflake's semi-autonomous installer.
#
# Runs on the installation ISO as root on tty1. The ISO carries the target's
# complete system closure, so this never evaluates the flake and never needs
# the network: `nixos-install --system` copies the pre-built system to /mnt.
#
# The prompts are front-loaded: target disk, the generated-secret receipt, and
# an optional GitHub token. Everything destructive happens after the receipt is
# acknowledged. `nixos-install` then prompts for the *root* password; the user
# password is generated here, written to the target as a hash, and applied by
# the target's own first-boot service (modules/features/firstboot).
set -euo pipefail

HOST=portable
REPO_SRC=/iso/sunflake
DISKO_SRC=$REPO_SRC/modules/hosts/portable/_disko.nix
MARKER=/run/sunflake/started

USER_NAME=user
USER_UID=1001
USER_GID=100

SYSTEM=${SUNFLAKE_SYSTEM:-$(find /nix/store -maxdepth 1 -type d -name "*-nixos-system-${HOST}-*" -print -quit 2>/dev/null || true)}
HOME_GEN=${SUNFLAKE_HOME:-$(find /nix/store -maxdepth 1 -type d -name '*home-manager-generation' -print -quit 2>/dev/null || true)}

say() { printf '\n==> %s\n' "$*"; }
warn() { printf '\nWARNING: %s\n' "$*" >&2; }
die() {
  printf '\nERROR: %s\n' "$*" >&2
  exit 1
}

[ -d "$REPO_SRC" ] || die "$REPO_SRC is missing; is this the sunflake ISO?"
[ -e /sys/firmware/efi ] || die "not booted in UEFI mode"
[ -n "$SYSTEM" ] && [ -e "$SYSTEM" ] \
  || die "the target system closure is missing from the ISO"
if [ -e "$MARKER" ]; then
  die "the installer already started; remove $MARKER to run it again"
fi

# Mark before any prompt or destructive step: the tty1 profile must not
# relaunch the installer after a failure (or a Ctrl-C), or a partial install
# would be repartitioned on the next login.
mkdir -p /run/sunflake
touch "$MARKER"

# --- Target disk -----------------------------------------------------------
# Never pick automatically. The installer USB is identified by its volume label
# and excluded; the operator still has to type the device name twice.
usb_device=$(blkid -L sunflake-installer 2>/dev/null || true)
usb_disk=""
if [ -n "$usb_device" ]; then
  usb_disk=$(lsblk -no PKNAME "$usb_device" 2>/dev/null | head -n1 || true)
fi

say "Disks"
lsblk -dno NAME,SIZE,MODEL,SERIAL,TRAN | sed 's/^/  /'

disk=${SUNFLAKE_DISK:-}
if [ -z "$disk" ]; then
  printf '\nThe target disk will be destroyed. '
  read -r -p "Type its name (for example nvme0n1): " disk
fi
disk=${disk#/dev/}

[ -b "/dev/$disk" ] || die "/dev/$disk is not a block device"
[ "$(lsblk -dno TYPE "/dev/$disk" 2>/dev/null | tr -d '[:space:]')" = "disk" ] \
  || die "/dev/$disk is not a whole disk"
if [ -n "$usb_disk" ] && [ "$disk" = "$usb_disk" ]; then
  die "/dev/$disk is the installer USB"
fi

read -r -p "Type $disk again to confirm destruction: " confirm_disk
[ "$confirm_disk" = "$disk" ] || die "disk confirmation did not match"

# --- Firmware state --------------------------------------------------------
# Informational only: enrollment happens on the installed system's first boot.
setup_mode=0
for file in /sys/firmware/efi/efivars/SetupMode-*; do
  [ -e "$file" ] || continue
  setup_mode=$(od -An -tu1 -j4 -N1 "$file" 2>/dev/null | tr -d '[:space:]' || true)
done

if [ "$setup_mode" = "1" ]; then
  say "Secure Boot: firmware is in setup mode; Lanzaboote will enroll its keys on first boot."
else
  warn "firmware is not in setup mode. The first boot will generate and stage"
  warn "Lanzaboote keys, but the enrollment boot cannot complete until the"
  warn "firmware is reset to setup mode. Secure Boot will stay off until then."
fi

# --- Secrets ---------------------------------------------------------------
say "Generating secrets"
passphrase() { xkcdpass -n "$1" -d '-'; }

luks_root_pass=$(passphrase 6)
luks_vault_pass=$(passphrase 6)
account_user_pass=$(passphrase 5)
# Root is not generated: nixos-install prompts for it at the end of the install.

cat <<EOF

====================== INSTALL RECEIPT ======================
host:                 $HOST
disk:                 /dev/$disk  (destroys everything on it)

LUKS root passphrase: $luks_root_pass
LUKS vault passphrase: $luks_vault_pass
account $USER_NAME password: $account_user_pass

Root password:        you will be prompted for it after the install.
============================================================

These are printed once. Only a hash of the user password is written to the
target, and the first boot removes it.
EOF

read -r -p "Type 'recorded' after writing them down: " recorded
[ "$recorded" = "recorded" ] || die "aborted before touching the disk"

# --- Partition, format, mount ---------------------------------------------
umask 077
mkdir -p /run/sunflake
printf '%s' "$luks_root_pass" > /run/sunflake/root.pass
printf '%s' "$luks_vault_pass" > /run/sunflake/vault.pass

cat > /run/sunflake/disk.nix <<EOF
{ lib, ... }:
let
  base = import $DISKO_SRC;
in
lib.recursiveUpdate base {
  disko.devices.disk.main.device = "/dev/$disk";
  disko.devices.disk.main.content.partitions.cryptroot.content.passwordFile = "/run/sunflake/root.pass";
  disko.devices.disk.main.content.partitions.vault.content.passwordFile = "/run/sunflake/vault.pass";
}
EOF

say "Partitioning /dev/$disk (disko)"
disko --mode destroy,format,mount --yes-wipe-all-disks /run/sunflake/disk.nix

rm -f /run/sunflake/root.pass /run/sunflake/vault.pass /run/sunflake/disk.nix

# --- Install the pre-built closure ----------------------------------------
# Copy the system closure into the target store first. `nixos-install
# --system` alone runs `nix-env --store /mnt --set`, which cannot see the live
# store and substitutes the whole closure from cache.nixos.org; with no network
# that is a wall of "could not find host" errors. `nix copy` reads the live
# (squashfs) store, so this copy is local, and the install then finds
# everything in /mnt and needs no network.
say "Copying the pre-built $HOST system closure to the target"
nix copy --no-check-sigs --to "local?root=/mnt" "$SYSTEM"
test -e "/mnt$SYSTEM" || die "the system closure was not copied to /mnt"

# Root is left to nixos-install's own prompt: no --no-root-passwd, so root is
# never locked. This needs the operator at the machine.
say "Installing the pre-built $HOST system (no network needed)"
say "Set the *root* password when nixos-install prompts for it"
nixos-install --root /mnt --no-channel-copy --system "$SYSTEM"

# --- Account password ------------------------------------------------------
# The user account is created during the target's first-boot activation, so a
# chpasswd here would be overwritten. Write a hash instead; the target's
# sunflake-firstboot-passwords service applies it after activation and before
# the display manager, then removes the file.
say "Staging the $USER_NAME password for first boot"
user_hash=$(openssl passwd -6 "$account_user_pass")
install -d -m 700 /mnt/var/lib/sunflake
printf '%s:%s\n' "$USER_NAME" "$user_hash" \
  > /mnt/var/lib/sunflake/initial-passwords
chmod 600 /mnt/var/lib/sunflake/initial-passwords
test -s /mnt/var/lib/sunflake/initial-passwords

# --- Pre-seed the home generation -----------------------------------------
# Optional: the target can rebuild it later, but copying it now avoids the
# Caelestia/Quickshell build on the laptop.
if [ -n "$HOME_GEN" ] && [ -e "$HOME_GEN" ]; then
  say "Copying the pre-built home generation"
  nix copy --no-check-sigs --to "local?root=/mnt" "$HOME_GEN" \
    || warn "home generation copy failed; 'rebuild home' will build it"
fi

# --- Repository and token --------------------------------------------------
say "Copying the repository"
install -d -o "$USER_UID" -g "$USER_GID" "/mnt/home/$USER_NAME/Projects"
cp -a "$REPO_SRC" "/mnt/home/$USER_NAME/Projects/sunflake"
chmod -R u+w "/mnt/home/$USER_NAME/Projects/sunflake"
chown -R "$USER_UID:$USER_GID" "/mnt/home/$USER_NAME/Projects/sunflake"

token=""
printf '\nGitHub token for the private inputs (needed by "rebuild home").\n'
read -r -s -p "Paste it, or press Enter to skip: " token || true
printf '\n'
if [ -n "$token" ]; then
  install -d -m 700 -o "$USER_UID" -g "$USER_GID" \
    "/mnt/home/$USER_NAME/.config/nix"
  printf 'access-tokens = github.com=%s\n' "$token" \
    > "/mnt/home/$USER_NAME/.config/nix/nix.conf"
  chown "$USER_UID:$USER_GID" "/mnt/home/$USER_NAME/.config/nix/nix.conf"
  chmod 600 "/mnt/home/$USER_NAME/.config/nix/nix.conf"
else
  warn "no token written; add it before running 'rebuild home'"
fi

# --- Verify before reboot --------------------------------------------------
say "Verifying the install"
test -s /mnt/var/lib/sunflake/initial-passwords \
  || die "the first-boot password file is missing"
test -e /mnt/nix/var/nix/profiles/system \
  || die "the installed system profile is missing"

# --- Done ------------------------------------------------------------------
cat <<EOF

============================= DONE =============================
Installed $HOST on /dev/$disk.

First boot:
  1. Remove the USB and reboot.
  2. Log in as $USER_NAME with the password from the receipt.
     (The first boot applies it before the greeter appears.)
  3. Secure Boot: the first boot generates and stages the Lanzaboote keys,
     then reboots; systemd-boot enrolls them. Check with:
         bootctl status | grep 'Secure Boot'
  4. TPM2 unlock for the root volume:
         sudo sunflake-secureboot
     (add --vault to enroll the vault too)
  5. Home configuration:
         rebuild home

Keep both LUKS passphrases and the root password. If Secure Boot ever prevents
booting, disable it in firmware and boot the previous generation.
===============================================================
EOF

read -r -p "Press Enter to power off, or Ctrl-C to stay in the shell... " _
systemctl poweroff
