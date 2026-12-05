# Body for `writeShellApplication` (modules/installer/default.nix).
# Automated sunflake installer for tty1 on the live ISO.

die() { printf 'sunflake-install: %s\n' "$*" >&2; exit 1; }
info() { printf '\n==> %s\n' "$*"; }

[ -d /sys/firmware/efi ] || die "UEFI firmware required (/sys/firmware/efi missing)"

mkdir -p /run/sunflake
chmod 700 /run/sunflake

info "sunflake automated installer"

# 1. Network check (needed to clone sunflake and substitute from cache.nixos.org)
check_net() {
  curl -fsSL --max-time 5 https://cache.nixos.org/nix-cache-info >/dev/null 2>&1
}

while ! check_net; do
  echo "No network connectivity. Launching nmtui..."
  nmtui || true
  # Give DHCP a moment to settle after nmtui exits.
  for _ in 1 2 3 4 5; do
    check_net && break
    sleep 1
  done
  if ! check_net; then
    read -r -p "Still offline. Retry nmtui? [Y/n] " ans
    case "${ans:-Y}" in
      [Nn]*) die "network is required for installation" ;;
    esac
  fi
done
echo "Network OK."

# 2. Host selection
read -r -p "Host to install [tower]: " host
host="${host:-tower}"
case "$host" in
  tower|portable|server) ;;
  *) die "unknown host '$host' (expected tower, portable, or server)" ;;
esac

# 3. Disk selection (exclude USB devices)
info "Available internal disks:"
lsblk -dno NAME,SIZE,MODEL,TRAN | awk '$NF != "usb"'
echo ""
read -r -p "Target disk name (e.g. nvme0n1 or sda): " disk
[ -n "$disk" ] || die "no disk specified"
[ -b "/dev/$disk" ] || die "/dev/$disk is not a block device"

read -r -p "Type 'WIPE /dev/$disk' to confirm destroying all data on /dev/$disk: " confirm
[ "$confirm" = "WIPE /dev/$disk" ] || die "aborted by user"

# 4. Passphrases & account passwords
read_secret() {
  local prompt="$1" var1 var2
  while true; do
    read -r -s -p "$prompt: " var1; echo "" >&2
    read -r -s -p "Confirm $prompt: " var2; echo "" >&2
    if [ -n "$var1" ] && [ "$var1" = "$var2" ]; then
      printf '%s' "$var1"
      return 0
    fi
    echo "Values did not match or were empty. Try again." >&2
  done
}

info "Credentials"
root_luks="$(read_secret "LUKS passphrase for cryptroot (/)")"
vault_luks="$(read_secret "LUKS passphrase for vault (/data)")"
root_pass="$(read_secret "root account password")"
user_pass="$(read_secret "user account password")"

umask 077
printf '%s' "$root_luks" > /run/sunflake/root.pass
printf '%s' "$vault_luks" > /run/sunflake/vault.pass

# 5. Partition and mount with disko using the pinned _disko.nix on the ISO,
#    then verify /mnt is actually mounted before writing anything.
info "Partitioning /dev/$disk with disko"
[ -f "/iso/sunflake/modules/hosts/$host/_disko.nix" ] \
  || die "missing /iso/sunflake/modules/hosts/$host/_disko.nix"

cat > /run/sunflake/disk.nix <<EOF
{ lib, ... }:
{
  imports = [ /iso/sunflake/modules/hosts/$host/_disko.nix ];
  disko.devices.disk.main.device = lib.mkForce "/dev/$disk";
  disko.devices.disk.main.content.partitions.cryptroot.content.passwordFile = "/run/sunflake/root.pass";
  disko.devices.disk.main.content.partitions.vault.content.passwordFile = "/run/sunflake/vault.pass";
}
EOF
disko --mode destroy,format,mount /run/sunflake/disk.nix

for mp in /mnt /mnt/nix /mnt/boot /mnt/home /mnt/srv /mnt/data; do
  mountpoint -q "$mp" || die "$mp is not mounted after disko"
done

# 6. Clone sunflake directly onto the target disk (not RAM tmpfs)
info "Cloning https://github.com/ineptalchemist/sunflake.git"
mkdir -p /mnt/home/user/Projects /mnt/tmp
chmod 1777 /mnt/tmp
export TMPDIR=/mnt/tmp

rm -rf /mnt/home/user/Projects/sunflake
git clone --depth 1 https://github.com/ineptalchemist/sunflake.git /mnt/home/user/Projects/sunflake
chown -R 1001:100 /mnt/home/user/Projects

# 7. Install NixOS from the cloned checkout
info "Installing NixOS (#$host)"
nixos-install --root /mnt --no-root-passwd --no-channel-copy \
  --flake "/mnt/home/user/Projects/sunflake#$host"

# 8. Set account passwords
info "Setting root and user passwords"
printf 'root:%s\nuser:%s\n' "$root_pass" "$user_pass" > /mnt/tmp/sunflake-passwords
chmod 600 /mnt/tmp/sunflake-passwords
nixos-enter --root /mnt -c '/nix/var/nix/profiles/system/sw/bin/chpasswd < /tmp/sunflake-passwords'
rm -f /mnt/tmp/sunflake-passwords

touch /run/sunflake/done

info "Install complete!"
echo "After rebooting:"
echo "  1. Log in as 'user' at SDDM (choose Hyprland (uwsm-managed))."
echo "  2. Run 'rebuild home' to activate the user environment."
if [ "$host" = "tower" ]; then
  echo "  3. Regenerate hardware config: nixos-generate-config --no-filesystems --show-hardware-config"
fi
echo ""
read -r -p "Reboot now? [Y/n] " rb
case "${rb:-Y}" in
  [Nn]*) echo "Dropping to shell. Run 'reboot' when ready." ;;
  *) reboot ;;
esac
