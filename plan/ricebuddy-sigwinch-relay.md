# ricebuddy: relay SIGWINCH into the sandbox

Status: **implemented upstream** in `ineptalchemist/ricebuddy` (`8484a9b`,
followed by `210e4ef`). This note keeps the diagnosis; the code and the
user-facing documentation live in that repository.

## The bug

A full-screen program inside the sandbox did not reflow when the terminal was
resized. The pty dimensions were correct (`stty size` matched the window), so
the geometry crossed the boundary fine; nothing told the program it had changed.

`--new-session` makes bubblewrap call `setsid()`, and bubblewrap 0.12.0 never
gives the new session a controlling terminal (`tty_nr=0`). On a resize the
kernel signals only the foreground process group of the session that owns the
pty — the launcher's session, not the sandbox's. An in-process `SIGWINCH`
handler cannot help because the signal is process-group-directed.

This affected every full-screen program, not just the OpenCode TUI.

## The fix

Keep `--new-session`, but stop `exec`-ing the sandbox. Run it in the background
and relay the signal:

```sh
"${ARGS[@]}" /bin/bash -c "$USER_CMD" &
SANDBOX_PID=$!

relay_winch() {
  kill -WINCH "-$SANDBOX_PID" 2>/dev/null || true
}
trap relay_winch WINCH

status=0
while :; do
  wait "$SANDBOX_PID" || status=$?
  kill -0 "$SANDBOX_PID" 2>/dev/null || break
done
exit "$status"
```

`-$SANDBOX_PID` is a process group because bwrap becomes a session leader; its
children share the pgid. `kill -0` comes after `wait` so a real exit is not
mistaken for a trap. `--die-with-parent` still guarantees no stray sandbox.

## Verification

`nix build .#checks.<name>.ricebuddy-check` covers shellcheck plus the argv
pins; a `grep -q -- '-WINCH'` pin covers the text the argv cannot show. On a
real terminal, run a shell inside the sandbox with a `WINCH` trap and resize:
before the fix nothing prints, after it one line per resize.

## Consumer

No change in sunflake: `modules/features/ricebuddy` only supplies the agent,
`hyprctl` and the git identity; the sandbox is an imported flake. After
merging, `nix flake update ricebuddy` and rebuild.
