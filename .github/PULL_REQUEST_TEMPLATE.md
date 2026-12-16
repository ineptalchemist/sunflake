<!-- One logical change per PR. Agents commit locally; the human pushes and merges. -->

## Summary

<What changes and why. Keep it short.>

Closes #

## How verified

<!-- Commands and actual results. Delete steps that do not apply. -->

- [ ] `nix fmt -- --ci`
- [ ] `nix flake check`
- [ ] built the affected configs (`nix build .#...`)
- [ ] VM / real hardware test (for system or desktop changes)

## Risk and rollback

<What could break, and how to undo it (previous generation, rollback, reinstall).>

## Agent

<Harness + model if an agent authored this; otherwise "human" or delete this section.>
