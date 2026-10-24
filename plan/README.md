# Plans and field notes

Working notes kept in the tree so a reinstall does not lose the reasoning
behind it. They are not user documentation: `README.md` is the overview and
`docs/` holds the reference docs (`partitioning.md`, `srt.md`).

Status is current as of 2026-10-23: the btrfs layout, the shared buddy
workspace and the installer ISO are in the tree; nothing is applied to a machine
yet.

| note | status | keeps |
| --- | --- | --- |
| [`encrypted-vault-and-agent-isolation.md`](encrypted-vault-and-agent-isolation.md) | partly superseded | vault/LUKS design, sops-nix, the UID-boundary argument |
| [`hyprland-session-lock-crash.md`](hyprland-session-lock-crash.md) | fixed | the protocol bug, its evidence, why the mitigation is safe |
| [`sddm-greeter-login-audit.md`](sddm-greeter-login-audit.md) | fixed, follow-ups open | greeter QML fix, exit-101 panic, session-stack audit |
| [`switchable-desktop-shell.md`](switchable-desktop-shell.md) | not started | Caelestia/DMS selector design and traps |
| [`sunflake-buddy-user.md`](sunflake-buddy-user.md) | superseded by the three-buddy implementation (2026-10-23) | shared `buddy` account, bridge and repo layout |
| [`sunflake-caelestia-app-wheel.md`](sunflake-caelestia-app-wheel.md) | planned | hold-to-open radial launcher design |
| [`ricebuddy-sigwinch-relay.md`](ricebuddy-sigwinch-relay.md) | implemented upstream | why the sandbox missed resizes, and the relay |
| [`sunflake-hyprland-riglet.md`](sunflake-hyprland-riglet.md) | implemented | how the compositor config is mapped for agents |

## What is not in this repository

The ground rule is no secrets. These are needed after a wipe and must be
restored from somewhere else:

- the LUKS passphrase — the disk is unrecoverable without it;
- SSH private keys (`~/.ssh`) — `server` only accepts the committed public key;
- GPG keys and the login keyring;
- `gh` auth (`gh auth login`) and the GitHub token in `~/.config/nix/nix.conf`,
  which is what makes the private `buddybox` input evaluable;
- OpenCode/provider credentials (`opencode auth login`, or let `srt-opencode`
  seed its own copy);
- browser profiles (Zen/Firefox), Proton app data and other Flatpak state under
  `~/.var/app` and `~/.local/share/flatpak`.

Wallpapers are no longer on that list: they live in
[`../wallpapers/`](../wallpapers/) and are installed by `home/wallpapers.nix`.

## Other checkouts

These are separate repositories, clean and pushed, so their notes survive
independently:

- `~/Projects/buddybox` → `github:ineptalchemist/buddybox` — the sandbox
  library and its own README/status notes.
- `~/Projects/solflake` → `github:ineptalchemist/solflake` — the earlier flake;
  its `DMS-SWITCH-NOTES.md` is committed there.
- `~/Projects/void-arc/nixos` → `git.voidarc.co.uk/voidarc/nixos` — the other
  machine's configuration.
