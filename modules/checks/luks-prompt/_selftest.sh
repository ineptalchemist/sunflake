#!/usr/bin/env bash
# Injects one drift at a time into one host's configuration and asserts that
# modules/checks/luks-prompt catches it. The check is otherwise only exercised
# in its passing state, which is exactly the state that stays green when an
# assertion is wrong.
#
# Slow on purpose: each case is a fresh evaluation and build (~1 min with a
# warm store). Run it after changing the check.
#
# It never touches the working tree: every case is an impure `nix eval` that
# extends tower-amd's modules (and, when the drift needs it, swaps another
# host's device in), builds the check derivation with `nix build`, and reads
# the expected error from the build log.
set -euo pipefail

repo=${1:-$(git rev-parse --show-toplevel)}

# name | expected error fragment | nix expression extending tower-amd
cases=(
  'plymouth|Plymouth is enabled|{ boot.plymouth.enable = true; }'
  'foreign-keymap|console.keyMap|{ console.keyMap = "fr"; }'
  'console-param-last|move off the display|{ boot.kernelParams = [ "console=ttyS0" ]; }'
  'tries-not-indefinite|tries=0|{ boot.initrd.luks.devices.cryptroot.crypttabExtraOpts = lib.mkForce [ "discard" ]; }'
  'ask-password-suppressed|nothing would show the passphrase prompt|{ boot.initrd.systemd.suppressedUnits = [ "systemd-ask-password-console.path" ]; }'
  'keyboard-module-missing|lacks atkbd, i8042|{ boot.initrd.availableKernelModules = lib.mkForce [ "nvme" ]; }'
)

fail=0
for case in "${cases[@]}"; do
  IFS='|' read -r name fragment module <<<"$case"
  echo "== $name"

  drv=$(
    nix eval --impure --raw --expr "
      let
        f = builtins.getFlake (toString $repo);
        lib = f.inputs.nixpkgs.lib;
        c = f.nixosConfigurations.tower-amd.extendModules { modules = [ (${module}) ]; };
        check = (import $repo/modules/checks/luks-prompt/_facts.nix {
          inherit lib;
          pkgs = f.inputs.nixpkgs.legacyPackages.x86_64-linux;
          hosts = { tower-amd = c.config; };
        }).check;
      in check.drvPath
    " 2>/dev/null
  ) || {
    echo "error: $name does not evaluate" >&2
    fail=1
    continue
  }

  out=$(nix-store --realise "$drv" 2>&1) && rc=0 || rc=$?
  if [ "$rc" -eq 0 ]; then
    echo "error: $name was not caught (the check passed with the drift)" >&2
    fail=1
  elif ! grep -qF -- "$fragment" <<<"$out"; then
    echo "error: $name failed for the wrong reason; expected '$fragment' in:" >&2
    echo "$out" >&2
    fail=1
  else
    echo "ok: caught"
  fi
done
if [ "$fail" -ne 0 ]; then
  echo "luks-prompt-selftest: FAILED" >&2
  exit 1
fi
echo "luks-prompt-selftest: all ${#cases[@]} cases behaved as expected" >&2

