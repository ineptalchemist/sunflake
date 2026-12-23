# Zed, the GUI editor.
#
# Why Zed and not Kate: Caelestia already ships a Zed theme, so the editor's
# chrome and syntax colours follow the shell's palette on every scheme change.
# The CLI writes ~/.config/zed/themes/caelestia.json at runtime; the `themes`
# option here is deliberately unused, because Home Manager must not own that
# path. `home/full.nix` turns `enableZed` on for this full-profile editor.
#
# `disable_ai` is the single switch that removes the agent panel, edit
# prediction and inline assistant. Telemetry is off as well. The Nix and Lua
# grammars are not in the Zed package: `extensions` asks Zed to fetch them from
# its registry on first launch, which is the one runtime download in this file.
{ pkgs, ... }: {
  programs.zed-editor = {
    enable = true;

    userSettings = {
      theme = "Caelestia";
      disable_ai = true;
      telemetry = {
        metrics = false;
        diagnostics = false;
      };

      # The shell uses Rubik and the font set provides JetBrains Mono Nerd
      # Font (modules/system/fonts). Naming them here keeps the editor in the
      # same typeface family as the rest of the desktop; sizes stay at Zed's
      # defaults so the 1.6-scale panel is not pre-tuned against a guess.
      ui_font_family = "Rubik";
      buffer_font_family = "JetBrainsMono Nerd Font";
    };

    extensions = [
      "nix"
      "lua"
    ];

    # Left false on purpose: `defaultEditor` would set EDITOR/VISUAL to
    # `zeditor --wait`, so `git commit` from a terminal would block on a GUI
    # window. Flip it to true if that is the wanted behaviour.
    defaultEditor = false;
  };

  # VS Code alongside Zed: the Jujutsu extension (visualjj) is the GUI half of
  # the jj workflow, and it is the only editor integration packaged for this
  # tree. Both VS Code and the extension are unfree, so they are allowed by
  # name here and nothing else is.
  nixpkgs.config.allowUnfreePredicate =
    pkg:
    builtins.elem (pkgs.lib.getName pkg) [
      "vscode"
      "vscode-extension-visualjj-visualjj"
    ];

  programs.vscode = {
    enable = true;
    profiles.default.extensions = [ pkgs.vscode-extensions.visualjj.visualjj ];
  };
}
