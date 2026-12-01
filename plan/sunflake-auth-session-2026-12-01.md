# Session 2026-12-01: the stale token that stopped rebuilds, and `sunflake-auth`

Status: **record** — feature in `3df683c`, design note in `57d702c`, encrypted
token in `4a057e0`. `main` is five commits ahead of `origin/main`; the push is
still to be run by the human (the agent's push was blocked by harness
permissions, not by git).

## The report

> The gh authentication tokens for my "buddybox" and corresponding buddies seems
> to have expired, preventing my rebuilds from landing.

"buddybox and corresponding buddies" = the five private flake inputs
(`buddybox`, `ricebuddy`, `codebuddy`, `notebuddy`, `rootbuddy`). "Rebuilds not
landing" = `rebuild sys` / `rebuild all` failing at flake evaluation.

## What it actually was

Not an expired token — a **stale copy** of one.

- All six repositories are private, so Nix needs `access-tokens =
  github.com=<token>` to fetch the five inputs.
- There are three auth surfaces: the `gh`/git keyring (OAuth, read live); Nix's
  **copied** `access-tokens` in the **user** and **root** nix.conf; and the
  sandbox, which holds no token and uses the gc-rooted store.
- On this machine the user's `~/.config/nix/nix.conf` was in sync with `gh` and
  worked; **root's** `/root/.config/nix/nix.conf` was stale. `rebuild sys`/`all`
  run `sudo nixos-rebuild switch`, so they used root's copy and 401'd on a
  private input — while `gh auth status` looked fine. That split is the tell.
- The same failure had happened once before:
  `shared/inbox/audit-repositories-2026-10-28.md` item 6 ("Nix GitHub token
  rotated… HTTP 401").

## The decision

Hybrid, then simplified:

- A **read-only fine-grained PAT** is the credential for Nix — six repos,
  `Contents: read-only`, 365-day expiry — stored encrypted in
  `secrets/portable.yaml`. Much narrower than the `gho_` token with `repo`
  scope that it replaces.
- `sunflake-auth` is **one command**, and the single writer: it syncs `gh`/git,
  then writes the token into both 0600 nix.conf files, preferring the sops PAT,
  falling back to `gh auth token`, and taking `GITHUB_NIX_TOKEN` to rotate
  (which it writes back into sops).
- **Not** an activation-time sync: a module reading the sops secret at
  activation races `sops-install-secrets` and can clobber a just-rotated token.
- **Not** `/etc/nix/nix.conf`: world-readable, and it would hand the sandbox the
  token.
- **`use-gh-auth` is unavailable** in Nix 2.34.9 here.

## What was built

```
modules/features/auth/default.nix       package + flake.nixosModules.auth
modules/features/auth/sunflake-auth.sh  the command
modules/hosts/portable/default.nix      imports the module
docs/install.md, README.md, plan/README.md, flake.nix   docs
plan/sunflake-auth.md                   the durable design note
```

## Audit findings fixed before commit

- token-bearing `mktemp` files leaked on failure → 0700 temp dir + `EXIT` trap;
- a pasted PAT's trailing newline corrupted the line → stripped;
- `grep` was not in `runtimeInputs` (`coreutils` has no `grep`) → `gnugrep`;
- a failing `gh auth setup-git` aborted the whole repair → warning instead;
- running as root misroutes the user file and lacks creds → guard;
- the docs' `sudo tee` failed without `/root/.config/nix` → `install -d` first.

## Verified

`nix fmt -- --ci`; `shellcheck` (via the package build); `nix flake check`;
`portable` toplevel builds; `sops set`/`--extract` round-trip against the admin
key; isolated smoke tests (0600 write, minimal-PATH runtime deps, trailing-
newline strip, temp-dir cleanup on failure).

## On-machine audit after rollout

- `~/.config/nix/nix.conf`: 0600, `github_pat_…` (93 chars).
- sops `github-nix-token` decrypts to exactly the deployed user token.
- `sunflake-auth` present in the running generation; user fetch of `buddybox` OK.
- `rebuild all` succeeded — the root/`sudo` path that had been failing.
- gc-root fix active; the sandbox check loop is covered again.

## State at the end

- Commits: `3df683c` (feat), `57d702c` (design note), `4a057e0` (encrypted
  token), after the pre-existing `5fc862f` and `bb517b0`.
- `main` is five ahead of `origin/main`. **The push was blocked by the harness's
  permission rules** (`permission.rejected` on `git push`), so the human runs
  `git push origin main`.
- Rotation: `GITHUB_NIX_TOKEN=<new> sunflake-auth` → `rebuild all` (yearly, or on
  a leak).

## Follow-ups (not done)

- push (human).
- optional: a desktop launcher for `sunflake-auth` like `rebuild`'s entries;
  install it on `tower`/`server`; avoid the brief argv exposure of `sops set` by
  editing sops by hand on rotation.
- the ricebuddy riglet's "daemon holds the token" wording is still wrong — that
  is a separate repository, tracked in `sandbox-check-loop-gc-roots.md`.

## Lessons

- "Expired" tokens are usually **rotated** OAuth tokens that left a stale
  *copy* behind. The keyring keeps gh/git working; the copy breaks Nix.
- The tell is the split: `gh auth status` healthy, `nix` 401/404 on a private
  input.
- sops is the source of truth for *storing* the credential; `sunflake-auth` is
  the source of truth for *applying* it, to both user and root, without an
  activation race.
