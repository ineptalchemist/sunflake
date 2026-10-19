---
name: sunflake-install
description: Install sunflake onto a machine for the first time: Secure Boot, the hardware configuration, nixos-install, and the four steps that fail silently.
---

# Installing sunflake on a machine

A first install is **not** a rebuild. `nixos-rebuild` assumes NixOS is already
running; a new machine needs `nixos-install` from the installer ISO, and
`nixos-install --flake` fetches the flake's *inputs* over the network.

Work it in this order. Four of these steps fail quietly rather than loudly.

## 1. Secure Boot off

NixOS's systemd-boot is unsigned, so firmware with Secure Boot enabled refuses to
boot it. Disable Secure Boot in firmware setup, or sign the bootloader with
`lanzaboote` — extra setup, deliberately not part of this configuration.

If the installer cannot see the internal disk *at all*, the firmware is probably
set to Intel VMD/RST rather than AHCI.

## 2. Get the repository onto the machine, and the installer online

The repository is private, so cloning it on the installer needs credentials; a
copy on a USB stick avoids that and is the simpler route. Either way, bring the
installer online first (`nmtui`) — the inputs come from the network.

## 3. Regenerate the hardware configuration, and stage it

Each host's `_hardware-configuration.nix` is a **placeholder**: invented device
paths and empty kernel-module lists. It exists so the tree evaluates on a machine
that is not the host, and **it will not boot**. It is also what supplies the
initrd's `availableKernelModules` and the CPU microcode, neither of which is on by
default.

```sh
sudo nixos-generate-config --show-hardware-config \
  > <repo>/modules/hosts/<host>/_hardware-configuration.nix
git -C <repo> add -A
```

`<repo>` is normally `~/Projects/sunflake`; `<host>` is one of `tower`,
`portable`, `server`.

The `git add` is not tidiness. A flake inside a git working tree is read as the
*tracked* tree, so an unstaged file is invisible to `nixos-install` and the stub
is used instead — with no warning and no error.

## 4. Install, then give the account a password

No password is committed, and NixOS locks an account whose shadow entry is empty.
Until `passwd` runs, the account can neither log in at the console nor `sudo` —
there is no way in at all.

```sh
sudo nixos-install --flake <repo>#<host>   # prompts for a root password
passwd user                                 # at the console, as root, after the first boot
```

`user` is the name every host declares. If the installer created a different
one, change it everywhere it is named — the host's `configuration.nix`,
`home/<host>.nix` (all three hosts have one), and the matching `"<user>@<host>"`
key in `modules/home-manager.nix` — or the machine ends up with two accounts.

## Afterwards

- The first boot is the real test. Building and evaluating prove very little:
  this repository's hosts have never been booted.
- A headless host needs its SSH key in place **before** first boot — key-only
  auth, with no password fallback. Losing that key with no console access means
  booting the installer again to get back in.
- To regenerate a hardware configuration after a hardware change, re-run step 3
  rather than editing the file by hand.

The build, format and check loop afterwards belongs to the
`sunflake-conventions` riglet.
