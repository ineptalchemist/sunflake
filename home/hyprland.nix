# Hyprland's configuration, user level. The compositor itself is enabled in
# modules/features/hyprland.
#
# The config itself is Lua under home/hypr/, deployed as a tree rather than
# embedded here, because the tree grows Caelestia's modules and because
# `~/.config/hypr/scheme/current.lua` — which the caelestia CLI rewrites when
# the colour scheme changes — must stay outside Home Manager's control.
# Ownership:
#
#   ~/.config/hypr/{hyprland.lua,...}   Home Manager, from home/hypr/
#   ~/.config/hypr/scheme/current.lua   the CLI, at runtime
#   ~/.config/hypr/.luarc.json          the home-manager hyprland module
#   ~/.config/caelestia/hypr-vars.lua   Home Manager (sunflake's deltas)
#   ~/.config/caelestia/hypr-user.lua   Home Manager (non-variable overrides)
#
# `configType` is set explicitly so a stateVersion bump cannot silently change
# the format.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  hyprland = config.wayland.windowManager.hyprland.finalPackage;

  # The reload Home Manager would have done for its own generated file — it is
  # attached to the tree's `onChange` instead. Both binaries come from the
  # store: the activation environment has no PATH to rely on.
  #
  # `onChange` on a recursive entry always runs — Home Manager's comparison is
  # per entry, and the entry is the whole directory — so every switch reloads
  # even when nothing changed. That is deliberate: it also picks up a
  # `scheme/current.lua` the CLI rewrote, and `config-only` is idempotent.
  reloadHyprland = ''
    (
      XDG_RUNTIME_DIR=''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
      if [[ -d "/tmp/hypr" || -d "$XDG_RUNTIME_DIR/hypr" ]]; then
        for i in $(${hyprland}/bin/hyprctl instances -j | ${pkgs.jq}/bin/jq ".[].instance" -r); do
          ${hyprland}/bin/hyprctl -i "$i" reload config-only
        done
      fi
    )
  '';
in
{
  # The terminal, plus the tools Caelestia's CLI shells out to. The package
  # wraps its *own* PATH, and a keybind runs in the user's environment — so
  # anything the CLI calls has to be here. gpu-screen-recorder is deliberately
  # absent: only `caelestia record` needs it.
  home.packages = with pkgs; [
    ghostty
    fuzzel # clipboard and emoji pickers
    grim
    slurp
    swappy # screenshot annotation
    hyprpicker # colour picker
    libnotify # notify-send
  ];

  wayland.windowManager.hyprland = {
    enable = true;
    configType = "lua";

    # UWSM owns the session; home-manager's own systemd integration would start
    # a competing session target. Flip back to true if the shell starts but
    # cannot see the compositor.
    systemd.enable = false;

    # Deliberately no `settings`/`extraConfig`: the module only writes
    # `hypr/hyprland.lua` when one of them is non-empty, and the tree below
    # owns that file — setting either would put two writers on one path.
  };

  # The whole tree, recursively linked into `~/.config/hypr/`. Files the tree
  # does not contain are left alone, which is what lets the CLI keep
  # `scheme/current.lua` next to it.
  xdg.configFile."hypr" = {
    source = ./hypr;
    recursive = true;
    onChange = lib.mkIf (hyprland != null) reloadHyprland;
  };

  # Sunflake's deltas from the dots' defaults, deployed next to the CLI's own
  # config because that is where the tree's entry looks for them.
  xdg.configFile."caelestia/hypr-vars.lua".source = ./hypr-vars.lua;
  xdg.configFile."caelestia/hypr-user.lua".source = ./hypr-user.lua;
}
