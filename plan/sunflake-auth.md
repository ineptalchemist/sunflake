# `sunflake-auth`: the GitHub token for the private inputs

Status: **implemented 2026-12-01** (`modules/features/auth`, commit `3df683c`).

## Why this exists

`flake.nix` pins five **private** repositories as inputs:

```
buddybox, ricebuddy, codebuddy, notebuddy, rootbuddy   (github:ineptalchemist/…)
```

They are private, so Nix fetches their source trees with an `access-tokens`
entry for `github.com` in a `nix.conf`. Everything else — `nixpkgs`,
`home-manager`, `sops-nix`, `rigup` — is public and fetches anonymously.

The failure this addresses is not a missing credential but a **stale copy** of
one. `access-tokens` is a literal token copied into a file, and in the default
setup it is the interactive `gh` token. `gh auth login` (or a scope refresh)
mints a *new* OAuth token and revokes the old one; the keyring moves, so `gh`
and `git` keep working, but the `nix.conf` copy now 401s. A fine-grained PAT has
the same shape of failure when it expires.

The symptom is a rebuild that cannot evaluate the flake:

```
error: unable to download
 'https://github.com/ineptalchemist/buddybox/archive/…tar.gz': HTTP error 401/404
```

`gh auth status` looks healthy. That mismatch — gh works, nix does not — is the
tell. It is already on record once in
`shared/inbox/audit-repositories-2026-10-28.md` (item 6): a stale value that
returned HTTP 401 was replaced by hand. This note is the durable fix.

## Where authentication actually happens

Three surfaces, deliberately not one credential:

1. **`gh` + `git` (the human).** `gh auth login` stores an OAuth token
   (`gho_…`) in the login keyring; `gh auth setup-git` writes a credential
   helper into `~/.gitconfig`. Git reads the keyring live. This is the source of
   truth for interactive work.

2. **`nix` (the flake evaluation).** Nix reads `access-tokens` from a *file*:
   - `~/.config/nix/nix.conf` — `rebuild home`, `nix flake check`, `nix build`
   - `/root/.config/nix/nix.conf` — `sudo nixos-rebuild switch` (`rebuild sys`/`all`)

   Flake input *fetching is client-side* (the daemon builds; it does not fetch),
   so whoever runs `nix` needs the token in *their* config. That is why both
   `user` and root matter.

3. **The `buddy` sandboxes.** They hold **no** token by design (`access-tokens`
   is empty). They build against the shared store, and the five private input
   source trees are gc-rooted by `system.extraDependencies`
   (`modules/system/nix/default.nix`, see `sandbox-check-loop-gc-roots.md`). The
   sandbox logs 404s only when a source has been collected and must be
   re-fetched; the fix for that is the gc root, not a credential.

## The design

**A read-only, repo-scoped fine-grained PAT is the credential; `sunflake-auth`
is the one command that puts it where Nix reads it.**

### The token

A fine-grained PAT, scoped to the six repositories (`buddybox`, `ricebuddy`,
`codebuddy`, `notebuddy`, `rootbuddy`, `sunflake`), **Contents: read-only**,
365-day expiry (the maximum for fine-grained PATs). It can read those six repos
and do nothing else — no write, no issues/PRs/actions/secrets, no other repos.
That is a strict improvement on the old setup, which copied a `gho_` token with
`repo` scope (full read/write to every owned repo) into root's `nix.conf`.

It lives encrypted in `secrets/portable.yaml` as `github-nix-token`, managed by
the existing sops-nix setup (recipients: the `portable` host key and the admin
key). Nothing is committed in clear.

### The command

`sunflake-auth` (system package, like `rebuild`) is a single command with no
subcommands:

1. `gh auth status`, running `gh auth login` if needed, then
   `gh auth setup-git` (non-fatal: the nix repair is independent).
2. Picks the token: `$GITHUB_NIX_TOKEN` → sops `github-nix-token` →
   `gh auth token` (bootstrap fallback). Stray whitespace is stripped.
3. Writes `access-tokens = github.com=<token>` into both the `user` and root
   `nix.conf` (0600), replacing only that line and preserving anything else.
4. If `GITHUB_NIX_TOKEN` was supplied, stores it back into sops (rotation).
5. Verifies both accounts can fetch `github:ineptalchemist/buddybox`; on
   rejection it prints how to rotate.

### Why the command writes, not an activation script

A NixOS module that reads `sops.secrets."github-nix-token"` at activation
sounds more declarative, but it races `sops-install-secrets`: activation scripts
run before systemd restarts the secrets service, so the script can read the
*old* secret and write it over the token `sunflake-auth` just rotated in. The
command is deterministic and side-steps the ordering entirely. The token still
lives in sops; the command is what applies it.

### Why not `/etc/nix/nix.conf`

It is world-readable and the `buddy` uid can read it. With a read-only PAT the
blast radius is smaller than before, but the least-privilege choice is two 0600
files, and it keeps the sandbox tokenless (which the gc-root design assumes).

### Why not `use-gh-auth`

Nix 2.34.9 rejects it as an unknown experimental feature here, and it would
require a `gh` login for root as well. The copied file is the mechanism
available.

## Procedure

### Bootstrap (fresh install — the flake must evaluate before the command exists)

```sh
# 1. create the fine-grained PAT (see above)
# 2. seed both files so the next evaluation can fetch the private inputs
sudo install -d -m 700 /root/.config/nix
printf 'access-tokens = github.com=%s\n' '<PAT>' | sudo tee /root/.config/nix/nix.conf >/dev/null
sudo chmod 600 /root/.config/nix/nix.conf
install -d -m 700 ~/.config/nix
printf 'access-tokens = github.com=%s\n' '<PAT>' > ~/.config/nix/nix.conf
chmod 600 ~/.config/nix/nix.conf
# 3. install the command and store the PAT in sops
rebuild all
GITHUB_NIX_TOKEN=<PAT> sunflake-auth
git add secrets/portable.yaml   # the encrypted PAT is now tracked
```

On a machine where `user`'s `nix.conf` is already valid (only root's is stale),
the manual seed can be skipped: `GITHUB_NIX_TOKEN=<PAT> nix run .#sunflake-auth`.

### Reauth

- **PAT near expiry (yearly).** Create a new one, then
  `GITHUB_NIX_TOKEN=<new> sunflake-auth`, then `rebuild all`.
- **`gh auth login` rotated the interactive token.** Nix is unaffected — it uses
  the PAT. If the files were still on the old `gh` token (pre-PAT), run
  `sunflake-auth` with no argument.
- **A rebuild cannot fetch a private input.** Run `sunflake-auth`; it prints
  which account failed and why.

## Guards in the implementation

The script is defensive because it handles a secret:

- the token bodies are written in a 0700 `mktemp -d` removed by an `EXIT` trap,
  so a failed `sudo` (wrong password, cancel) never leaves a token in `/tmp`;
- a pasted PAT's trailing newline is stripped before it reaches `nix.conf`;
- it refuses to run as root (`$HOME` would be `/root`, and root has neither the
  gh login nor the sops admin key);
- `grep` comes from `gnugrep` in `runtimeInputs`, not the inherited `PATH`;
- it verifies both accounts before declaring success.

## Files

```
modules/features/auth/default.nix       the package + flake.nixosModules.auth
modules/features/auth/sunflake-auth.sh  the command body
modules/hosts/portable/default.nix      imports self.nixosModules.auth
docs/install.md                          the bootstrap step
README.md, plan/README.md, flake.nix     pointers
```

## Verification

```sh
nix fmt -- --ci
nix flake check
nix build .#nixosConfigurations.portable.config.system.build.toplevel
GITHUB_NIX_TOKEN=<PAT> sunflake-auth        # then: both fetch results OK
```

Observed at implementation: `nix fmt -- --ci` clean; `nix flake check` passes;
the `portable` toplevel builds; `sops set`/`--extract` round-trips against the
admin key; isolated smoke tests confirm the 0600 write, the minimal-PATH
runtime deps, the trailing-newline strip, and temp-dir cleanup on failure.
