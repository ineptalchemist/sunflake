# Plan: switchable desktop shell (Caelestia ⇄ DankMaterialShell)

Status: **not started.** Saved 2026-10-18. The tree still runs Caelestia only.

## Goal

Make the shell a one-line choice per host, so trying DMS is:

```sh
# edit home/<host>.nix:  sunflake.shell = "dms";
nix run .#home-manager -- switch --flake .#user@portable
```

No commented-out blocks and no smeared diffs; exactly one shell enabled at a
time. Home Manager is standalone here, so a swap is a home switch — no root, no
system rebuild, no reboot.

## Why it is cheap

Both are Quickshell shells for Hyprland. `~/.config/caelestia/` and
`~/.config/DankMaterialShell/` are independent, so there is no data migration.
The real work is the Hyprland glue, and that belongs in one place.

## Design

### Option

In `home/common.nix`:

```nix
options.sunflake.shell = lib.mkOption {
  type = lib.types.enum [ "caelestia" "dms" ];
  default = "caelestia";
  description = "Which desktop shell to run on this host.";
};
```

Per-host choice lives in `home/<host>.nix`.

### Flake input

```nix
dms = {
  url = "github:AvengeMedia/DankMaterialShell";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

The module output is `homeModules.dank-material-shell`, option namespace
`programs.dank-material-shell`. nixpkgs carries the package but not the module,
so the flake is required. `programs.quickshell` exists in HM 26.05.

### Hyprland split

Split `home/hyprland.nix` into a common block (monitor, gaps/borders, terminal,
workspaces, mouse) and a per-shell block selected by `config.sunflake.shell`.
The blocks differ in mechanism, not just names:

| action | Caelestia | DMS |
| --- | --- | --- |
| launcher | `hl.dsp.global("caelestia:launcher")` | `dms ipc call spotlight toggle` |
| lock | `caelestia:lock` | `dms ipc call lock lock` |
| clipboard / emoji | `caelestia clipboard` / `emoji -p` | `dms ipc call clipboard toggle` |
| brightness / media | `caelestia:*` globals | `dms ipc call …` |
| restart | `systemctl --user restart caelestia` | `systemctl --user restart dms` |
| layer rules | `caelestia-*` | `dms`, `dms:bar`, `dms:dankisland` |
| window rule | `org.quickshell` | `com.danklinux.dms` |

`caelestia:*` are Hyprland global shortcuts; DMS uses `dms ipc` commands. A
guessed DMS command does not error — it silently does nothing. Verify each with
`dms ipc call <thing> --help`.

### Gating

`home/caelestia.nix` and a new `home/dms.nix` are each wrapped in
`lib.mkIf (config.sunflake.shell == "…")`. Import both modules and both shell
packages; only the selected `mkIf` configures anything.

**Trap, mirror of the Caelestia one:** setting
`programs.dank-material-shell.settings` writes `settings.json` as a read-only
store symlink, so DMS's settings GUI can no longer persist. Leave `settings`
empty and let the GUI own the file.

### DMS Hyprland fragments

Do **not** add `require("dms.*")` at first. DMS's docs warn against it under
Home Manager, and declarative fragments would make its compositor settings
read-only. Option B, if dynamic theming is wanted later: create the empty
fragments in a `home.activation` step (not `home.file`) so DMS can rewrite
them, then append the requires in the DMS Lua block.

## Swap procedure

1. Set `sunflake.shell = "dms"` (or `"caelestia"`) in `home/<host>.nix`.
2. `nix run .#home-manager -- switch --flake .#user@<host>`.
3. Log out and back in; a mid-session swap leaves the old service around.
4. Check `systemctl --user status dms.service` (or `caelestia.service`) and that
   the other shell is not active.

Never enable both. The enum prevents it declaratively, but a manual
`caelestia shell` / `dms run` can still start a second instance.

## Open questions

- Which host defaults to which shell?
- Declarative DMS settings (read-only GUI) or runtime GUI? Lean: GUI.
- DMS plugins as the reason to prefer it long-term?

## Validation

`nix fmt -- --ci`, `nix flake check`, and build both combinations:
`nix build .#homeConfigurations."user@portable".activationPackage`. A flake in
a git tree reads the tracked tree — `git add` first.
