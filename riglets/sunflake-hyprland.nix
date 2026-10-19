# Riglet: the compositor's Lua config — a map of it.
#
# Deliberately narrow, and deliberately not a sourcebook of rules. The
# sunflake-conventions riglet already owns: the `~/.config/hypr/` ownership
# table, the order a change belongs in (`hypr-vars.lua` → `hypr-user.lua` →
# a marked delta), the `hypr-lua` check, and every trap that does not error.
# Repeating any of it here would be a second copy to keep in sync.
#
# What was missing is the *shape of the tree*. `sunflake-conventions` lists
# `hypr/` as one line; nothing said which of the twelve Lua files owns which
# setting, and half of them are upstream's, kept verbatim for re-syncs. So:
# one line per file, and the two questions that decide where an edit goes.
#
# No tools. This is a map, not a toolbelt — `hyprctl` is already on the
# sandbox's PATH (modules/features/ricebuddy) and `statix`/`deadnix` come from
# sunflake-conventions.
self:
{ lib, ... }:
{
  config.riglets.sunflake-hyprland = {
    meta = {
      description = "Map of Hyprland's Lua config: which file owns which setting, and whether it is ours or the Caelestia dots'";
      intent = "sourcebook";
      disclosure = lib.mkDefault "lazy";
      status = "stable";
      version = "0.1.0";
      keywords = [
        "hyprland"
        "lua"
        "caelestia"
        "compositor"
        "keybind"
        "config"
        "desktop"
      ];
      whenToUse = [
        "changing the compositor's config"
        "adding or moving a keybind, window rule or layer rule"
        "a setting looks like it should be there and is not"
        "an edit to home/hypr/ and you need to know which file owns it"
      ];
    };

    docs = ./docs/sunflake-hyprland;
  };
}
