# shellcheck shell=bash
# Enroll a LUKS2 volume in the TPM2, bound to PCR 7 only.
#
# PCR 7 measures the Secure Boot policy, not the kernel or initrd: a rebuild
# does not invalidate the token, which is why this is the rebuild-proof choice.
# It must run *after* Lanzaboote has enrolled its keys and the firmware reports
# `Secure Boot: enabled (user)`; enrolling in setup mode would bind the token to
# the wrong PCR value.
set -euo pipefail

root_device=/dev/nvme0n1p2
vault_device=/dev/nvme0n1p3
enroll_vault=0

usage() {
  cat <<'EOF'
Usage: sunflake-secureboot [--vault] [--root-device DEV] [--vault-device DEV]

Enrolls the root LUKS volume in the TPM2 at PCR 7. With --vault, also enrolls
the vault. The existing passphrase remains valid; keep it.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --vault)
      enroll_vault=1
      shift
      ;;
    --root-device)
      root_device=${2:?--root-device needs a value}
      shift 2
      ;;
    --vault-device)
      vault_device=${2:?--vault-device needs a value}
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      printf 'unknown argument: %s\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if ! bootctl status 2>/dev/null | grep -q 'Secure Boot: enabled (user)'; then
  cat >&2 <<'EOF'
Secure Boot is not enabled in user mode yet.

Put the firmware in setup mode, boot once so Lanzaboote can generate and stage
its keys, then reboot so systemd-boot enrolls them. Only then can a TPM2 token
be bound to the right PCR 7 value.
EOF
  exit 1
fi

if [ ! -e /dev/tpmrm0 ] && [ ! -e /dev/tpm0 ]; then
  printf 'No TPM2 device found (/dev/tpmrm0 or /dev/tpm0).\n' >&2
  exit 1
fi

enroll_one() {
  local device=$1
  printf '\n==> %s\n' "$device"
  printf 'Enter this volume\x27s LUKS passphrase when prompted.\n'
  # Replace an existing TPM2 slot on a re-run; the passphrase slot is untouched.
  systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 "$device"
  cryptsetup luksDump "$device" | grep -A5 'Tokens:' || true
}

enroll_one "$root_device"
if [ "$enroll_vault" -eq 1 ]; then
  enroll_one "$vault_device"
fi

printf '\n==> sbctl verify\n'
sbctl verify || true

cat <<'EOF'

TPM2 enrollment complete. The passphrase slots are still valid, so a TPM
failure or a firmware/dbx update that changes PCR 7 does not lock you out.
Re-run this command after a firmware update if the TPM unlock stops working.
EOF
