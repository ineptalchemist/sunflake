# sunflake

A dendritic NixOS configuration: `flake-parts` composes the flake outputs and
`import-tree` auto-imports every `.nix` file under `modules/`. Adding a file adds
a module.

## Where things are

- `README.md` — the human view: layout, layers, the first-install sequence, and
  the Deferred list (what is deliberately absent, and why).
- `riglets/` and `rigup.toml` — a [rigup](https://github.com/YPares/rigup.nix)
  rig. Launching `opencode` on a sunflake host already runs with these riglets as
  context, so the detail is not repeated here: `sunflake-conventions` carries this
  tree's rules and the check loop, and `sunflake-install` carries the install
  sequence. Read them before changing anything.

## Two traps that do not error

- **A file under `modules/` must be a flake-parts module**, or carry a `_` prefix
  so import-tree skips it. A plain NixOS module imported as flake-parts takes
  every host down on infinite recursion.
- **A flake in a git working tree is read as the tracked tree**, so an unstaged
  file is invisible: `nix eval` and rebuilds quietly use the old tree. `git add`
  first, then evaluate.

## Ground rules

- **Nothing here has booted.** The hosts evaluate and build; treat runtime
  behaviour as unverified, and prefer building to reasoning.
- **No secrets in this repository.** It is private, but it ships no credentials —
  including no account password, which is set on the machine at install time.
