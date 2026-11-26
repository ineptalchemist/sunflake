# Sandbox check loop and GC roots

Status: **fix in tree; needs a `portable` rebuild to take effect.** Written
2026-11-26.

## Symptom

Inside the ricebuddy sandbox, `nix flake check` and the `portable` build began
failing before reaching any module:

```text
error: unable to download
 'https://github.com/ineptalchemist/buddybox/archive/2d6c78c…tar.gz': HTTP error 404
```

It had worked before. The 404 is not a token problem in the usual sense — the
sandbox was never supposed to hold a token.

## Root cause

The check loop worked **only off the shared store cache**, not a credential:

- The sandbox's nix has an empty `access-tokens` (by design, no credentials
  cross in), and flake input *fetching* happens client-side — so a fresh fetch
  of a private input is unauthenticated and GitHub answers 404.
- It worked before because the private inputs were already in the store, put
  there by the *host's* authenticated builds (the built `ricebuddy-sandbox`,
  `rootbuddy`, … are still present and gc-rooted).
- But flake input **sources are not gc-rooted** — only their built outputs are.
  `nix.gc` (`--delete-older-than 30d`, weekly) therefore collected the
  `-source` trees. Once gone, the sandbox had to re-fetch, and could not.

`nix flake archive --json --dry-run .` confirms the paths the sandbox needs
(e.g. `buddybox` → `rzagj6279sgl1pghrv4d2qkbipim17kv-source`); after a GC those
paths are absent from the store.

The base riglet's line *"nix eval and nix build go through the host daemon,
which holds the token"* is misleading: the daemon builds, but flake input
fetching is client-side and never sees the daemon's token.

## Fix

`modules/system/nix/default.nix` now puts the five private input sources in
`system.extraDependencies`, so they are part of the system closure and reachable
from the `/nix/var/nix/profiles/system` root:

```nix
system.extraDependencies = [
  inputs.buddybox.outPath inputs.ricebuddy.outPath inputs.codebuddy.outPath
  inputs.notebuddy.outPath inputs.rootbuddy.outPath
];
```

`inputs` is in scope because all three hosts pass `specialArgs = { inherit inputs; }`.
The write token stays on the host; nothing enters the sandbox.

## Verification

1. `sudo nixos-rebuild switch --flake .#portable` on the host (fetches + roots).
2. `nix path-info -r /run/current-system | grep -F 'rzagj6279…-source'` shows it.
3. Optionally `sudo nix-collect-garbage`, then re-check — it survives.
4. Sandbox `nix flake check` / `portable` build run again, no token, no 404.

## Follow-up

The `ricebuddy` riglet's "daemon holds the token" wording should be corrected in
that repo (a separate session — riglets are not edited from here).
