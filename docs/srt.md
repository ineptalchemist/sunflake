# srt (Anthropic Sandbox Runtime) on sunflake

Status: **prototype, opt-in.** `srt-opencode` is installed on `portable` but is
not the default launcher; `ricebuddy` remains the default. The package is
vendored from nixpkgs-unstable because nixos-26.05 does not carry it yet.

## What was tested

Built `sandbox-runtime` **0.0.79** from `pkgs/sandbox-runtime.nix` against this
flake's 26.05 nixpkgs, then exercised it directly on `portable`:

| test | result |
| --- | --- |
| run a command in the sandbox | works |
| `denyRead` of an allowed parent | `Permission denied` |
| write to `allowWrite` path | works |
| write outside `allowWrite` | `Read-only file system` |
| network with no allow-list | `CONNECT tunnel failed, response 403` |
| network with `allowedDomains = ["example.com"]` | works |
| domain not in the allow-list | 403 |
| Nix daemon via `allowAllUnixSockets` | `nix store info` says `Store URL: daemon` |
| `nix build nixpkgs#hello` | works, with `~/.cache/nix` writable |
| session bus / user systemd socket | masked as `/dev/null`; keyring unreachable |
| rig entrypoint under srt | `opencode v2.0.26` (`--standalone --version`) |
| `srt-opencode --version` | works; starts unauthenticated, as designed |
| `srt-opencode run --model …` | works; the model replied `srt-ok` |
| bash tool + repo write | works; created and read `srt-tool-test.txt` in the repo |

The wrapper and a non-interactive OpenCode run, including a bash tool call and
a repository write, have been exercised successfully. The **interactive TUI**
has not: test `srt-opencode` from a separate terminal or TTY before relying on
it. An early attempt before the wrapper gave OpenCode its own state tree
coincided with the host agent's server restarting; that has not recurred since
the separate `$HOME`/XDG tree and `--standalone` were added.

## How it is wired

`modules/features/srt` installs:

- `srt` itself;
- `srt-opencode`, a wrapper around the **sandbox rig** entrypoint
  (`self.rigs.<system>.sandbox-rig.entrypoint`);
- `/etc/srt/opencode.json`, the settings file (no secrets).

The wrapper gives OpenCode its own state tree:

```text
~/.local/state/srt-opencode/
  home/                    the sandbox's $HOME and XDG dirs
```

It runs OpenCode with `--standalone`, so the server stays inside the sandbox
instead of attaching to the host's background server.

**No credential is copied from the host.** The sandbox starts unauthenticated;
log in inside it once (`srt-opencode` then `opencode auth login`, or the
provider's flow), and the credential persists in
`~/.local/state/srt-opencode/home`. This is deliberate: the agent can never read
the host's provider credentials, and a copied credential would be readable by
every tool call in the sandbox.

The settings deliberately keep the host's OpenCode database, logs and cache out
of reach, and deny the local `service.json` password. The sandbox uses its own
copies under `~/.local/state/srt-opencode/home`.

## Usage

```sh
srt-opencode                         # interactive TUI; log in on first run
srt-opencode run --model opencode-go/deepseek-v4.1-flash "say hi"
SRT_SETTINGS=/path/to/settings.json srt-opencode
```

The wrapper passes `--standalone` before the OpenCode subcommand, so
`srt-opencode run ...` keeps its private server.

For a generic command under the same settings:

```sh
srt --settings /etc/srt/opencode.json -- some-command
```

For debugging, run `srt -d --settings /etc/srt/opencode.json -- ...` directly;
the wrapper does not add `-d`.

## Known limitations

- **Same UID, shared kernel.** srt is namespace/seccomp isolation for a
  semi-trusted agent, not a VM boundary. A kernel exploit escapes it.
- **No credential is copied in,** deliberately. The sandbox starts
  unauthenticated and keeps whatever is entered inside it; the host's provider
  credentials are never readable from the sandbox, which is the point. buddybox
  attempted the same copy in its launcher and it could never work there (it runs
  as `buddy`); the shared outbox note asks for its removal too.
- **`allowAllUnixSockets` is on** so `nix build` can reach the daemon. The
  session bus and user systemd socket are masked, but other Unix sockets in the
  filesystem view are reachable.
- **No cgroup limits.** srt does not cap CPU, memory or PIDs. Run it under
  `systemd-run --user --scope -p MemoryMax=...` if that matters, or move this
  to the `buddies` module later.
- **Network allow-list is provisional.** It covers `opencode.ai`, `models.dev`,
  GitHub and the Nix caches. If a provider or tool needs another domain, the
  proxy returns 403; add only the domain that is actually needed.
- **OpenCode project config.** This uses the rig entrypoint and the store
  config, not nono's OpenCode pack, so project `AGENTS.md` discovery is not
  deliberately disabled. Test that the rig still sees what it needs.
- **`/etc/srt/opencode.json` is world-readable.** It contains paths and domain
  names only; never add a credential to it.
- **Built-in `git status` quirk.** In the tool-call test, OpenCode's built-in
  `git status` listed untracked dotfiles (`.bashrc`, `.zshrc`, `.gitconfig`,
  …) that do not exist on the host; a direct `srt … git status` was clean.
  Prefer an explicit `git -C /home/user/Projects/sunflake status` in the bash
  tool until this is understood.

## Next steps

1. Run `srt-opencode` from a separate terminal and complete a short session;
   check that the private server, repository writes, and model calls work.
2. If it works, add systemd resource limits (or a `buddies` launcher) and
   decide whether the wrapper should be the default for one buddy.
3. Compare with `nono` on the same task. Its audit/rollback are the interesting
   additions; its credential injection is the one thing this wrapper
   deliberately does without.
4. Move the package back to `pkgs.sandbox-runtime` once 26.05 carries it.
