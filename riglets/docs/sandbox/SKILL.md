---
name: sandbox
description: You are running inside the ricebuddy bubblewrap sandbox — read this before anything that needs root, the keyring, or the host's home.
---

# You are inside the ricebuddy sandbox

You are an OpenCode agent in a bubblewrap sandbox on a NixOS host, scoped to one
repository. Everything below is what the *containment* changes. The tree's rules,
the `git add` trap and the check loop are in `sunflake-conventions` and are
unchanged.

## The one hard rule: there is no `sudo`

`sudo`, `su` and `doas` do not exist here, `/nix/store` is read-only, and there
is no way to acquire root. You cannot install, activate or change the system.

Your job is to get a change to the point where the human's one privileged command
finishes it. End your turn by naming it:

```sh
sudo nixos-rebuild switch --flake .#<host>              # system config
nix run .#home-manager -- switch --flake .#user@<host>  # user config — no sudo, run on the host
```

Validate by building, not by reasoning. For user config the equivalent of the
`toplevel` build is:

```sh
nix build .#homeConfigurations."user@<host>".activationPackage
```

The quoting is load-bearing: the attribute name contains an `@`.

## What is here

- **The repository**, read-write, at its real path — which is also `$PWD`. It is
  the same tree the human sees; there is nothing to hand over but a commit.
- **`/nix/store` (read-only) and `/nix/var/nix`**, so `nix` talks to the host
  daemon. You are an untrusted Nix user: builds execute on the host, and
  `nix build`, `nix eval`, `nix flake check` work normally. `nix store info`
  should report `url: daemon`. Do not try to disable the build sandbox or add a
  substituter — an untrusted user cannot, and it will fail in a confusing way.
- **`$HOME`**, the sandbox's own directory, which persists across launches. It is
  not the host's home, and there is no copy of it here.
- **The compositor.** Wayland and Hyprland IPC sockets are bound and `hyprctl` is
  on `PATH`, so `hyprctl monitors` and friends work against the running session.
  A GUI tool launched from here appears on the human's screen.

## What is not

- The host's `$HOME`, `~/.ssh`, `~/.gnupg`, `/etc/nixos`, `/root` — none of it is
  mounted. If you need to know what the host's live config says, read the
  repository, not `/etc`.
- The **D-Bus session bus** and the **user systemd socket**: both are masked, so
  the keyring (`org.freedesktop.secrets`) is unreachable and `systemctl --user`
  cannot work. If something genuinely needs either, say so rather than hunting
  for a way around it.
- **Git credentials.** `git push` will fail. Commit if the work warrants it; the
  human pushes.

The network is the host's, unfiltered. This is containment for a trusted agent —
it prevents accidental damage and credential access — and it is not a boundary
against hostile code.

## opencode, in here

- The harness runs with this rig, so the sandbox notice is in your instructions
  rather than in a file you must remember to read.
- Credentials were imported once from the host's `opencode auth export` and live
  in this home. `opencode auth list` shows what is available.
- The managed background service is pinned to a port of its own here, so commands
  that use it work. If one ever complains that the port is in use, the escape
  hatch is a private server instead: `opencode --standalone` for the TUI, and
  `opencode run --standalone ...` for a one-shot run.
- `mcp-nixos` is pinned to a store path, so it works without a network fetch.
