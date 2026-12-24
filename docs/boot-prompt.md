# The LUKS boot prompt

Status: **policy, implemented and checked 2026-12-21.** What the passphrase
prompt on an encrypted host is allowed to do, the facts behind it as the
configuration evaluates them, and how to verify it. The check that enforces it
is `modules/checks/luks-prompt` (`nix build .#checks.x86_64-linux.luks-prompt`).
Storage layout: [`partitioning.md`](partitioning.md). Install runbook:
[`install.md`](install.md).

## The policy

1. **One prompt: `cryptroot`.** The root pool is the only device stage 1
   unlocks. The vault is `noauto` and `/data` is `noauto`, so nothing asks for
   them at boot; they are unlocked on demand (below).
2. **The prompt is visible on the console.** No graphical splash before it, and
   the ask-password agent runs on `/dev/console`.
3. **The prompt uses the session's keyboard layout.** `us` on every host, in
   the initrd as well as the session.
4. **The prompt cannot time out.** No service timeout, no device-wait
   timeout, no passphrase-entry timeout, and no give-up after N wrong tries.
5. **A wrong passphrase is retried.** It is refused and asked again.

## Evaluated facts (`tower-amd`, 2026-12-21)

Read from the evaluated configuration and from the built initrd
(`nix build .#nixosConfigurations.tower-amd.config.system.build.initialRamdisk`
and the extracted `initrd`), not assumed. `portable` and `tower-nvidia`
evaluate to the same values; `tower-amd-plain` and `server` have no LUKS.

| Fact | Value | Where it comes from |
| --- | --- | --- |
| stage 1 | systemd | `boot.initrd.systemd.enable` (the 26.05 default) |
| stage-1 crypttab | `cryptroot /dev/disk/by-partlabel/sunflake-tower-amd-cryptroot - timeout=0,tries=0,discard`<br>`vault /dev/disk/by-partlabel/sunflake-tower-amd-vault - noauto` (other hosts use their own per-host labels) | `modules/system/storage` + disko |
| prompts at boot | `cryptroot` only | `noauto` on `vault` |
| `/data` | `/dev/mapper/vault`, btrfs, `compress=zstd,noatime,noauto` | `modules/system/storage` |
| console keymap | `KEYMAP=us` in the initrd's `/etc/vconsole.conf` | `console.keyMap` (`modules/system/locale`) |
| XKB layout | `us` | `services.xserver.xkb.layout` |
| session layout | `kb_layout = "us"` | `home/hypr/hyprland/input.lua` |
| Plymouth | off on every host | `boot.plymouth.enable` |
| console log level | `4`, no `quiet` | `boot.consoleLogLevel`, `loglevel=4` |
| `console=` params | none | `boot.kernelParams` |
| keyboard in initrd | `atkbd`, `i8042`, `usbhid`, `hid_generic` (and the `hid_*` family) | `boot.initrd.availableKernelModules`, present in the built initrd |
| vconsole in initrd | `/etc/vconsole.conf` = `KEYMAP=us`; the unit ships in the initrd and udev starts it when the console appears | `console.earlySetup = false` still writes the initrd keymap |
| ask-password agent | `systemd-ask-password-console.path` enabled in `sysinit.target.wants`, starts `systemd-tty-ask-password-agent --watch --console` | initrd unit set |
| cryptroot service | `TimeoutSec=infinity`; `dev-mapper-cryptroot.device` gets `JobTimeoutSec=infinity` | `systemd-cryptsetup-generator` (probed on the real crypttab) |
| passphrase timeout | `timeout=0` (indefinite) | `crypttabExtraOpts`; systemd-cryptsetup's own default is also indefinite |
| tries | `tries=0` (indefinite) | `crypttabExtraOpts`; default is 3 |
| stage-1 emergency shell | locked: initrd `/etc/shadow` is `root:*:::::::` | `boot.initrd.systemd.emergencyAccess = false` |

### Why each one matters

**Hidden prompt.** Plymouth is the usual culprit: its splash can cover the
console prompt, and systemd's console ask-password units refuse to start while
`/run/plymouth/pid` exists. Plymouth is off on every host, so those conditions
pass and the prompt is printed to `/dev/console` by
`systemd-tty-ask-password-agent --console`. SDDM and Hyprland start after
switch-root and cannot cover it. A `console=` kernel parameter would move
`/dev/console` (it follows the last one), so the check refuses one that is not
`console=tty0` last.

**Keymap.** The prompt is typed on the initrd console, which is why a mismatch
with the session is dangerous: a passphrase that includes characters a foreign
layout moves (`-`, `_`, `/`, digits with shift) fails before anyone sees why.
The initrd loads the same `us` map the session uses (`systemd-vconsole-setup`
reads the initrd's `/etc/vconsole.conf`), and `systemd-ask-password-console.service`
is ordered `After=systemd-vconsole-setup.service`, so the layout is already
applied when the prompt reads keys. Keep `console.keyMap`, the XKB layout and
`home/hypr/hyprland/input.lua` on one layout: the check fails when any of them
differ, and an exception belongs in the check with a comment saying why.

**Keyboard drivers.** `atkbd`/`i8042` cover a built-in laptop keyboard,
`usbhid`/`hid_generic` a USB one. All four are in the initrd; the check fails
if one is dropped, because a passphrase that cannot be typed is the same
failure as a hidden prompt.

**Timeout while typing.** Three separate clocks can end the boot while
someone is typing:

- the **service** timeout (`TimeoutSec`) -- the generated cryptsetup unit sets
  `infinity`;
- the **device-wait** timeout (`JobTimeoutSec` on `dev-mapper-cryptroot.device`)
  -- the generator writes `JobTimeoutSec=infinity` for a boot-critical device;
- the **passphrase-entry** timeout and **tries** -- `systemd-cryptsetup`'s own
  `timeout=` (default indefinite) and `tries=` (default 3).

`tries=0` is a deliberate change: with the default of 3, three mistyped
passphrases end in the stage-1 emergency shell, which is locked (no root
password in the initrd, `emergencyAccess = false`), so the only way out is a
power cycle. `tries=0` keeps asking instead. It is not a brute-force shortcut:
each try is a full LUKS KDF pass, and anyone at the console can reboot and try
again anyway.

## Verify

Fast, static (both are flake checks):

```sh
nix build .#checks.x86_64-linux.luks-prompt -L   # this policy
nix build .#checks.x86_64-linux.drift -L         # vault stays noauto
```

Runtime, in the VM lane (`t_ada30ffd` in `sunflake-installer`): boot the
installed encrypted system, see exactly one `cryptroot` prompt, type a wrong
passphrase and then the right one, and confirm the boot continues with no
`vault` prompt and no `/data` mount. On hardware, the guarded runner
(`t_e3225f2a`) repeats it; `tower-amd-plain` cannot be used for this, because it
has no LUKS layout.

## Unlocking the vault on demand

```sh
sudo systemctl start systemd-cryptsetup@vault.service   # asks for the vault passphrase
sudo mount /data
# ...
sudo umount /data
sudo systemctl stop systemd-cryptsetup@vault.service
```

The vault's `noauto` entry is in both stage 1's crypttab and stage 2's
`/etc/crypttab` (`modules/system/storage`), so `systemd-cryptsetup@vault.service`
exists after switch-root and nothing starts it at boot. The runtime half of the
sequence (the passphrase is accepted, `/data` mounts, and closing it works) is
verified by the VM lane (`t_ada30ffd`).
