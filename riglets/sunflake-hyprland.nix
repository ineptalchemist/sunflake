# Riglet: the desktop layer — a map of it.
#
# Deliberately narrow, and deliberately not a sourcebook of rules. The
# sunflake-conventions riglet already owns: the `~/.config/hypr/` ownership
# table, the order a change belongs in (`hypr-vars.lua` → `hypr-user.lua` →
# a marked delta), the `hypr-lua` check, and every trap that does not error.
# Repeating any of it here would be a second copy to keep in sync.
#
# What was missing is the *shape of the desktop*. `sunflake-conventions` lists
# `hypr/` as one line and `shell.json` as one row; nothing said which of the
# twelve Lua files owns which setting, or that the Caelestia shell's `border`
# is a screen-edge band and an exclusive zone rather than a window border. So:
# one line per Lua file, one row per visual for the shell's settings, and the
# questions that decide which surface an edit belongs to.
#
# No tools. This is a map, not a toolbelt — `hyprctl` is already on the
# sandbox's PATH (modules/features/ricebuddy) and `statix`/`deadnix` come from
# sunflake-conventions.
self:
{ lib, ... }:
{
  config.riglets.sunflake-hyprland = {
    meta = {
      description = "Map of the desktop layer: Hyprland's Lua config and the Caelestia shell's settings — the bar and edge panels included; which file or key owns which visual, and ours versus upstream";
      intent = "sourcebook";
      disclosure = lib.mkDefault "lazy";
      status = "stable";
      version = "0.4.0";
      keywords = [
        "hyprland"
        "lua"
        "caelestia"
        "compositor"
        "keybind"
        "config"
        "desktop"
        "settings"
        "shell.json"
        "shell-tokens.json"
        "border"
        "bar"
        "drawers"
        "tokens"
        "appearance"
      ];
      whenToUse = [
        "changing the compositor's config"
        "changing the shell's border, bar, appearance or built-in apps"
        "resizing or rearranging the bar, or the drawers that slide out of the screen edges"
        "a size that looks like it should be a setting and is not"
        "a visual change did nothing, or changed the wrong layer"
        "adding or moving a keybind, window rule or layer rule"
        "a setting looks like it should be there and is not"
        "an edit to home/hypr/ and you need to know which file owns it"
      ];
    };

    docs = ./docs/sunflake-hyprland;
  };
}
