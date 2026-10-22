# sunflake-hyprland riglet

Status: **implemented** in `8c11478` with a follow-up in `3b61a8d`. This note
records what the riglet is for; the content is in
`riglets/docs/sunflake-hyprland/`.

## What it adds

A file-by-file map of Hyprland's Lua config tree, so an agent does not have to
reverse-engineer which of the twelve files owns which setting. It is a map, not
a toolbox: `hyprctl` already comes from the ricebuddy module, and
`statix`/`deadnix` from `sunflake-conventions`.

The riglet declares no tools. It is added to `sunflake-rig` in `rigup.toml`, so
`sandbox-rig` inherits it through `extends.self` without a second entry.

## What the doc says

- `hyprland.lua` is sunflake's; the rest is ported from
  `caelestia-dots/caelestia` (GPL-3.0-only). Deviations carry a
  `-- sunflake delta:` marker; do not tidy a ported file — use the overrides.
- Load order: seed `scheme/current.lua` → `variables` plus a shallow merge of
  `hypr-vars.lua` → the eight `hyprland/*.lua` modules → monitor, rules, binds →
  `hypr-user` last.
- The module table maps file to `hl.config` section, because the file name does
  not match the section name.
- Where a change belongs: a dots-exposed variable goes in `hypr-vars.lua`;
  everything else in `hypr-user.lua`; `variables.lua` is read-only.
- Keybinds all live in the entry. The `kb*` table defines 67 keys and none are
  read — it looks authoritative but is inert.
- The `hypr-lua` check catches syntax, not a dispatcher that does not exist.
  Probe live with `hyprctl eval 'assert(...)'`.

## Deliberately not duplicated

The ownership table, change order, check mechanics and traps stay in
`sunflake-conventions`; a second copy would drift.

## Known flake

`nix flake check` occasionally fails with `path '...-rig-doc-root.drv' is not
valid`. It alternates on the same tree, direct `nix eval` of the `.drv` always
succeeds, and it is a rigup/store write race under parallel evaluation. It will
look alarming when it appears.
