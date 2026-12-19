# Plans and field notes

Working notes kept in the tree so a reinstall does not lose the reasoning
behind it. They are not user documentation: `README.md` is the overview and
`docs/` holds the reference docs (`partitioning.md`, `srt.md`).

Open work and its urgency live as GitHub issues on the
[sunflake project board](https://github.com/users/ineptalchemist/projects/2);
the issues link back to the notes below, and a note's status row is updated
when its issue closes.

Status is current as of 2026-12-16: the btrfs/disko layout is applied on
`portable` (reinstalled 2026-10-26 from the minimal ISO with plain systemd-boot;
no Lanzaboote), the machine has usable accounts, and `portable`'s `user` and
`root` password hashes are managed by sops-nix (the host age key is on root).
`tower-amd`, `tower-nvidia` and `server` remain build-only, and the unencrypted
`tower-amd-plain` host is available for hardware debugging. The minimal ISO
carries the flake and the private inputs; the v1 and v2 auto-installers were
dropped (see the session note). **v3** adds `sunflake-install`, a terminal UI
over the same manual steps, for `tower-amd` first (with `tower-nvidia` and the
unencrypted `tower-amd-plain` also offered; see the
[v3 plan](sunflake-installer-v3-plan.md)). **v4** refines the flow into the
retro TUI with live step progress (see the
[v4 plan](sunflake-installer-v4-plan.md)).

The product roadmap (M1-M5) is [`vision.md`](vision.md); open work is on the
project board linked above.
[`../docs/install.md`](../docs/install.md) is the runbook: the automatic path
first, the manual path beneath it. The installer notes below are historical
except the v3 and v4 plans.

| note | status | keeps |
| --- | --- | --- |
| [`vision.md`](vision.md) | agreed 2026-12-16 | product vision, milestone ladder, update model |
| [`encrypted-vault-and-agent-isolation.md`](encrypted-vault-and-agent-isolation.md) | partly superseded | vault/LUKS design, sops-nix, the UID-boundary argument |
| [`hyprland-session-lock-crash.md`](hyprland-session-lock-crash.md) | fixed | the protocol bug, its evidence, why the mitigation is safe |
| [`sddm-greeter-login-audit.md`](sddm-greeter-login-audit.md) | fixed, follow-ups open | greeter QML fix, exit-101 panic, session-stack audit |
| [`sddm-greeter-cursor.md`](sddm-greeter-cursor.md) | fixed and verified 2026-12-02 | the serial-0 enter that hid the greeter cursor, the trace, and the weston patch |
| [`desktop-and-baseline-review.md`](desktop-and-baseline-review.md) | baseline fixes in tree (2026-12-06) | end-to-end boot/greeter/UWSM/compositor wiring review and completeness audit |
| [`sandbox-check-loop-gc-roots.md`](sandbox-check-loop-gc-roots.md) | fix in tree, needs rebuild | why the sandbox check loop 404s after a GC, and the gc-root fix |
| [`sunflake-auth.md`](sunflake-auth.md) | implemented 2026-12-01 | the private-input token, the read-only PAT in sops, and the single repair command |
| [`sunflake-auth-session-2026-12-01.md`](sunflake-auth-session-2026-12-01.md) | record; token installed, push pending | the diagnosis of the stale-token rebuild failure, and the rollout/audit |
| [`switchable-desktop-shell.md`](switchable-desktop-shell.md) | not started | Caelestia/DMS selector design and traps |
| [`sunflake-buddy-user.md`](sunflake-buddy-user.md) | superseded by the three-buddy implementation (2026-10-23) | shared `buddy` account, bridge and repo layout |
| [`sunflake-caelestia-app-wheel.md`](sunflake-caelestia-app-wheel.md) | planned | hold-to-open radial launcher design |
| [`ricebuddy-sigwinch-relay.md`](ricebuddy-sigwinch-relay.md) | implemented upstream | why the sandbox missed resizes, and the relay |
| [`sunflake-hyprland-riglet.md`](sunflake-hyprland-riglet.md) | implemented | how the compositor config is mapped for agents |
| [`sunflake-installer-automation.md`](sunflake-installer-automation.md) | v1, superseded | the original installer design, Secure Boot auto-enroll, TPM2 |
| [`sunflake-installer-session-2026-10-25.md`](sunflake-installer-session-2026-10-25.md) | record; resolved 2026-10-26 | why the automatic install failed and what was learned |
| [`sunflake-installer-v2-plan.md`](sunflake-installer-v2-plan.md) | dropped 2026-10-25 | the auto-installer plan; the offline copy never held, so the minimal ISO + manual install replaced it |
| [`sunflake-installer-v3-plan.md`](sunflake-installer-v3-plan.md) | in progress 2026-12-07 | `sunflake-install`: a Go TUI over the runbook's own commands, network-first, for `tower-amd` first and `tower-nvidia` |
| [`sunflake-installer-v4-plan.md`](sunflake-installer-v4-plan.md) | in progress 2026-12-18 | retro TUI theme, full guided flow, live step progress, hardware verification on tower-amd |
| [`sunflake-installer-v3-vm-handoff.md`](sunflake-installer-v3-vm-handoff.md) | ready to hand off | KVM/OVMF commands, requirements and acceptance criteria for smoke/e2e tests |

## What is not in this repository

The ground rule is no secrets. These are needed after a wipe and must be
restored from somewhere else:

- the LUKS passphrase — the disk is unrecoverable without it;
- the sops age keys — the host key at `/var/lib/sops-nix/key.txt` and the admin
  key at `~/.config/sops/age/keys.txt`; without the host key a reinstall cannot
  decrypt `secrets/portable.yaml`, and without the admin key you cannot edit it;
- SSH private keys (`~/.ssh`) — `server` only accepts the committed public key;
- GPG keys and the login keyring;
- `gh` auth (`gh auth login`, which stores the token in the login keyring) and
  the fine-grained, read-only GitHub PAT in `secrets/portable.yaml` that
  `sunflake-auth` copies into the 0600 `user` and root nix.conf files — that is
  what makes the private inputs evaluable. The git identity and the credential
  helper live in `~/.gitconfig`, outside this tree;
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
