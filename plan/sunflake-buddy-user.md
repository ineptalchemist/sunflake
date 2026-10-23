# Plan: sunflake `buddy` user for ricebuddy rigs

Status: **Superseded 2026-10-23** by the four rig repos and the three launchers
(`modules/features/buddy` + `modules/features/ricebuddy`); the Hyprland bridge
remains a later slice.
Scope: `portable` and `tower`; `server` keeps no agent sandbox.

## Goal

Move ricebuddy from "runs as you, contained by bwrap" to "runs as a separate
`buddy` user, contained by bwrap". One shared UID for all rigs; bwrap continues
to shape per-rig file access. This adds a hard DAC wall between the agent and
the human without the cost of one login per rig.

## Decisions

- **One shared `buddy` user**, not one per rig. Rig-vs-rig separation stays a
  bwrap concern and is explicitly not enforced by the kernel. Same-UID IPC
  (signals, runtime-dir sockets) remains possible between rigs.
- **`hyprctl` is read-only plus `reload`** through a filtering bridge. On a Lua
  config, `eval`, `dispatch`, `keyword`, `plugin`, `setprop` are all code
  execution as the human, so they are denied.
- **Separate clone**, not the human's checkout. The human's `.git` must never be
  writable by the agent (hooks and config are code execution as the human).

## Non-goals

Network isolation (`--share-net` stays), `proc` hardening, disk quotas, cgroup
limits, per-rig UIDs, and GUI rendering for the buddy.

## Layout

```text
/srv/buddy/src/sunflake        # buddy-writable, world-readable clone
/home/buddy                    # 0700; state + credentials
  .local/state/ricebuddy/      # sandbox $HOME
  .config/hypr/                # staged copy for --verify-config
/run/ricebuddy-bridge/hypr.sock  # bridge socket, owned by the human
```

The clone is world-readable so the human can rebuild from it without a
fetch/apply step.

## Slice A — identity and launch (implemented)

`modules/features/buddy/default.nix`, imported by the `portable` and `tower`
hosts:

- `buddy` gets uid 3000, group `buddies`, `/home/buddy` mode 0700, and **no
  password**. `machinectl` authenticates the human via polkit and opens the
  session; it never authenticates buddy.
- No `wheel`, `video`, `render`, `docker` or `networkmanager` group.
- `systemd.tmpfiles.rules` creates `/srv` and `/srv/buddy/src`.
- A polkit rule allows `org.freedesktop.machine1.host-shell` for the human.
- A `buddy` launcher runs:

  ```sh
  machinectl shell --uid=buddy \
    --setenv=SANDBOX_DISPLAY=0 \
    --setenv=SANDBOX_SERVICE_PORT=50974 \
    --setenv=SANDBOX_REPO=/srv/buddy/src/sunflake \
    .host /run/current-system/sw/bin/ricebuddy "$@"
  ```

`SANDBOX_DISPLAY=0` is required: ricebuddy otherwise binds the host's 0700
`$XDG_RUNTIME_DIR`, which buddy cannot traverse. The service port is offset
because `--share-net` still shares localhost with the human's rig (50973).

One-time seed, printed by the launcher if missing:

```sh
sudo mkdir -p /srv/buddy/src
sudo cp -a ~/Projects/sunflake /srv/buddy/src/
sudo chown -R buddy:buddies /srv/buddy/src/sunflake
```

## Slice B — Hyprland bridge (pending)

1. **ricebuddy**: add `extraBinds` and `extraEnv` to `mkRicebuddy` (it has no
   bind/env hook today) and extend the argv check.
2. **sunflake** `modules/features/buddy/hypr-bridge.nix`: a user service running
   as the human with an ~80-line Python filter. `SO_PEERCRED` allows only uid
   3000; one request per connection, max ~4 KiB, read to EOF.
   Allow: `version`, `clients`, `monitors`, `workspaces`, `activewindow`,
   `layers`, `binds`, `getoption`, `configerrors`, `devices`, `animations`,
   `status`, and bare `reload`. Deny everything else, including `[[BATCH]]`,
   `eval`, `repl`, `dispatch`, `keyword`, `plugin`, `setprop`, `output`, `kill`,
   `notify`.
3. **Launcher**: with `SANDBOX_DISPLAY=0` there is no inherited runtime dir, so
   create one and bind the bridge socket to
   `$XDG_RUNTIME_DIR/hypr/bridge/.socket.sock`; set
   `HYPRLAND_INSTANCE_SIGNATURE=bridge` (hyprctl only builds the path).
4. Give each rig a distinct `servicePort`; the default 50973 collides once rigs
   share a UID.
5. Reject `\n`, `\r`, `[[BATCH]]` and bodies over ~4 KiB.

## Slice C — loop and riglet (pending)

- Riglet says the repo is `/srv/buddy/src/sunflake` and that the human rebuilds
  from the tracked tree.
- Config check: stage `home/hypr` plus `hypr-vars.lua` under
  `$HOME/.config/hypr/`, then
  `XDG_RUNTIME_DIR=$HOME/.run Hyprland --verify-config`.
- `hyprctl` is read-only + `reload`; `eval`/`dispatch` will fail.
- No sudo, no host `$HOME`, no keyring.
- Human: `nixos-rebuild switch --flake /srv/buddy/src/sunflake#portable`.
- Review gate: `git -C /srv/buddy/src/sunflake diff` before rebuilding. The
  rebuild runs Nix as root, so the UID boundary ends there.

## Verified facts

- `Hyprland --verify-config` exits 1 on a bad file, 0 on a good one; needs
  `HOME` and `XDG_RUNTIME_DIR`, and works inside bwrap with no `/dev/dri`.
- `hyprctl` is plain text over `.socket.sock`; a fake instance signature works.
- `hyprctl keyword` fails on a Lua config ("Use eval"); `dispatch` is shorthand
  for `eval` and can execute commands.
- The socket dir is 0700, sockets 0755, and the signature changes every start.
- `users.users.<name>.homeMode` defaults to `"700"`.
- systemd 260.5's `machinectl` has `--setenv` and `--uid`; the `.host` polkit
  action is `org.freedesktop.machine1.host-shell`.
- `/srv` does not exist by default on NixOS; the tmpfiles rule creates it.
- `/run/ricebuddy-bridge` must live outside `/run/user/<you>` (0700).

## Risks and traps

- **Flake ownership**: git may report "dubious ownership" when the human
  evaluates a buddy-owned repo. Add `safe.directory = /srv/buddy/src/sunflake`
  for the human and root.
- **Rebuild is the trust boundary**: buddy-authored Nix runs as root at
  activation. Review or accept.
- **Shared network**: `--share-net` makes localhost/LAN reachable.
- **Same-UID IPC**: rigs can signal each other and share `/run/user/3000`.
- **Cold first eval as buddy**: `~/.cache/nix` is per-user, so inputs are fetched
  again once.
- **PTY in a PTY**: the SIGWINCH relay under `machinectl shell` is unverified;
  test a resize early.
- **Exit status**: `machinectl shell` does not propagate it.

## Verification checklist

1. `id buddy`; `sudo -l -U buddy` empty; `/home/buddy` is 0700.
2. `buddy` launches in `/srv/buddy/src/sunflake`; `git status` works.
3. `nix build` works as buddy through the daemon.
4. `Hyprland --verify-config` returns 0 on the staged config.
5. `hyprctl clients` works through the bridge; `eval`, `dispatch` and `keyword`
   all fail; `reload` works.
6. The human checkout is untouched and its diff is readable.
7. A window resize inside the agent TUI repaints.
