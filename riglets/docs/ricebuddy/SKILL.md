---
name: ricebuddy
description: The ricebuddy workflow on this NixOS tree — where the rules live, the privileged hand-off, and what to build.
---

# ricebuddy: the NixOS workflow

The sandbox's containment is in `sandbox`; this is the work it contains.

## The tree's rules

`sunflake-conventions` carries the dendritic layout, the `git add` trap, and the
check loop. Read it before changing anything.

## The privileged hand-off

`sudo`, `su` and `doas` do not exist here. Get a change to the point where the
human's one privileged command finishes it:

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

## Host tooling

- `mcp-nixos` is pinned to a store path, so it works without a network fetch.
- `hyprctl` is on `PATH`, from this nixpkgs, so it talks to the running
  compositor when display passthrough is enabled.
