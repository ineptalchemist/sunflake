# Hyprland session-lock crash

Status: **diagnosed and mitigated** on 2026-10-18. Commit `82be92f` added the
recovery knob; `5cae4b3` made the shell restart on a clean exit. No upstream
report was written, deliberately — see *Upstream* below.

## Failure

A lock client that dies while the session is locked leaves Hyprland locked with
no client. The protocol says the compositor must not unlock. With the default
`misc:allow_session_lock_restore = false`, every later lock request is denied,
and the deny path kills the requester:

1. `SessionLockManager` denies the new lock and calls `sendDenied()`, which
   marks it inert.
2. The client requests its lock surfaces; the inert lock's `get_lock_surface`
   handler returns early, so the `new_id` is never created.
3. When the client destroys that never-created surface, the compositor sees an
   unknown object and sends `wl_display.error(0, "invalid object N")`; the
   client's connection dies.

On 2026-10-18 this wedged `portable`: the dead client left the session locked,
the shell's next idle lock was denied and killed (exit 255), systemd restarted
the shell, but the session stayed locked and every new attempt would crash
again. Reboot was the only way out.

## Evidence

The compositor log shows the sequence:

```text
New sessionLock with id 42
Cannot re-lock, misc:allow_session_lock_restore is disabled
New wl_surface with id 43
ERR src/protocols/SessionLock.cpp:115 Lock is trying to send getLockSurface after it's inert
```

The requester then dies:

```text
wl_display#1: error 0: invalid object 46
WARN: The Wayland connection experienced a fatal error: Invalid argument
```

Production had the same shape at 18:50:30, with `caelestia-shell` exiting 255.
The reproduction was deterministic in a nested Hyprland: client A locks, client
B requests a lock, B dies. Killing A first is what happened in the field.

## Mitigation in the tree

- `home/hyprland.nix` sets `misc.allow_session_lock_restore = true`, so a new
  lock client can take over a stuck lock instead of being denied.
- `SUPER + L` carries `{ locked = true }`, because only locked binds fire while
  the compositor holds a lock; the key dispatches `caelestia:lock`, which is
  idempotent while locked.
- `home/caelestia.nix` forces `Restart=always` on `caelestia.service`, so a
  clean exit is recovered too.

Verified: `hyprctl getoption` reports `true`, the rig takes over a stuck lock,
and the session unlocks normally. Residual: a same-UID process can now take over
or dismiss a lock — it already could through the shell's IPC `lock.unlock`, and
physical-access attackers cannot reach the Wayland socket (`/run/user/1001` is
`0700`), so the practical threat model is unchanged.

## Upstream

Hyprland no longer accepts issues; reports go to Discussions. Its AI policy
forbids AI-authored reports and treats AI-generated tickets as a major offence,
so this file is internal only. If it is ever reported, write it personally.
Related: `hyprwm/Hyprland#16385` (monitor-gone variant, closed NOT_PLANNED).

Suggested upstream fix: create the `ext_session_lock_surface_v1` resource on
the inert and monitor-gone early-return paths, or post a protocol error at
request time.
