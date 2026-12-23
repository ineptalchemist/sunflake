# Contributing to sunflake

sunflake is a NixOS configuration meant to be managed by agents with a human in
the loop; the roadmap is in [`plan/vision.md`](plan/vision.md) and the working
notes are indexed in [`plan/README.md`](plan/README.md). Contributions of all
sizes are welcome.

## Where work is tracked

- Issues and the roadmap live on the
  [sunflake project board](https://github.com/users/ineptalchemist/projects/2).
  Open an issue using the forms; design questions have their own form.
- Milestones M1–M5 in `plan/vision.md` say what stage a change belongs to; M1
  (Apply with confidence) is the current focus.
- `plan/` holds working notes and `docs/` holds reference docs. Update the plan
  index when a note changes status.

## Before you open a pull request

Run from the repository root:

```sh
nix fmt -- --ci
nix flake check
```

`nix flake check` does not evaluate Home Manager configurations — build the ones
your change touches:

```sh
nix build .#homeConfigurations."user@<host>".activationPackage
```

For a change in shared home modules, evaluate the home `activationPackage`
`drvPath`s first and build one per unique derivation — the four graphical homes
currently share one derivation. A home-only change does not alter
`nixosConfigurations`, so skip the host toplevel build unless system modules or
their inputs changed.

For system/desktop changes, also run the relevant check and say how you tested
it (real-hardware tests are noted on the issue). Installer changes — the ISO,
`sunflake-install`, its VM tests — live in their own repository,
[`ineptalchemist/sunflake-installer`](https://github.com/ineptalchemist/sunflake-installer),
with its own contribution rules; host-side changes here may need a
`nix flake update sunflake` there to pick them up. The pull request template
asks for the commands and results.

## Conventions

- One logical change per commit and per pull request; reference the issue with
  `Closes #N`.
- Keep `main` green. The maintainer can push small changes directly; other
  changes go through a pull request (merge, squash or rebase are allowed).
- Commits follow Conventional Commits and the surrounding history (`docs:`,
  `home:`, `modules:`, `plan:` …); agent-authored commits may add an
  `Agent: <name>` trailer.
- Do not add unlicensed media: the wallpapers in `wallpapers/` are personal
  copies and are not covered by the MIT licence. New assets need a compatible
  licence.
- Never commit secrets, keys or tokens. Passwords in the tree are sops-encrypted
  only.

## Licence

Code and docs are MIT-licensed ([`LICENSE`](LICENSE)). By contributing, you
agree that your contribution is licensed under the same terms (inbound =
outbound); there is no CLA.

## Security and conduct

Report security problems privately as described in
[`SECURITY.md`](SECURITY.md), never in a public issue. Participation is governed
by the [Code of Conduct](CODE_OF_CONDUCT.md).
