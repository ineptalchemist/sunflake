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
  # The terminal's own config, which it otherwise would not have at all — it is
  # the one GUI app in this layer that carries no settings of our own, so it ran
  # on ghostty's defaults and the compositor could only draw its ring around a
  # window whose content was not centred in it.
  #
  # `window-padding-balance` is the fix, and its default is the reason the ring
  # looked off: the cell grid very rarely divides the window exactly, and with
  # balance off ghostty anchors the top-left cell to the edge and piles all of
  # the leftover on the right and bottom — measured on the first ghostty window
  # this file was written against, a 4-device-px margin at the top against 10 on
  # the right and 16 at the bottom. Hyprland centres its 1px ring on the *window
  # box*, so the content sat up-left inside it.
  #
  # `5` vertically, not ghostty's default `2`: padding is in points, so the
  # compositor's 1.6 scale multiplies it into device pixels — 2 lands on 3.2,
  # which is a margin straddling two pixels, and 5 lands on 8 exactly. The
  # arithmetic is the same as in home/hypr-vars.lua, which records it in full.
  # Ghostty has no fractional padding: the value is an integer of points (and it
  # takes separate left and right values if the two ever need to differ).
  #
  # Horizontally, 4 is the one step down from 5: 4 points x 1.6 = 6.4 device
  # pixels, so it is deliberately off the pixel grid. It is the smallest
  # reduction Ghostty can express, and on a window near the current size it can
  # let the grid take one more column — the visible side margin then tightens
  # by more than the 1.6 px the padding itself loses. That is the trade for
  # narrowing only the sides; vertical stays at the exact 5.
  #
  # `window-padding-color` is what stops the padding reading as a grey frame
  # around a full-screen TUI. Its default, `background`, paints the padding
  # with the terminal's own background; OpenCode (Palenight here), btop and
  # zellij each paint their own background over the cell grid, so the padding
  # showed the terminal colour instead. `extend` takes the nearest cell's
  # colour; `extend-always` is the fallback if Ghostty's heuristics leave the
  # top or bottom band unextended (they skip vertical extension when the
  # nearest row has default-background cells, is a prompt, or carries a
  # powerline).
  programs.ghostty = {
    enable = true;

    # No `~/.config/systemd/user/app-com.mitchellh.ghostty.service`: the
    # module's systemd integration is a startup-speed feature, and this tree
    # accounts for every unit it ships (the shell's is the only one behind the
    # lock screen). Ghostty runs fine without it.
    systemd.enable = false;

    # The module would otherwise also register ghostty's syntax with bat —
    # a change to another application's config, for a nicety nobody asked for.
    installBatSyntax = false;

    # Both paddings are 0: the grid against the ring, no margin. Kept after
    # trying it on 2026-10-20.
    #
    # Zero padding is not zero margin on every side: `window-padding-balance`
    # splits the sub-cell remainder — the viewport is rarely an exact multiple
    # of the cell — across all four edges, up to half a cell. Setting it false
    # would hug the top-left cell to the edge but dump the whole remainder on
    # the right and bottom, the off-centre ring the option was set to fix
    # (measurement above). So 0 is as flush as a cell grid gets while staying
    # centred.
    #
    # The 4/5 rationale above is the fallback, not dead history: it carries the
    # pixel arithmetic for returning to a visible inset. At zero,
    # `window-padding-color` has nothing to paint, but `window-padding-balance`
    # is still doing the centring; both stay correct for a non-zero value.
    settings = {
      window-padding-x = 0;
      window-padding-y = 0;
      window-padding-balance = true;
      window-padding-color = "extend";
    };
  };

  # The terminal, plus the tools Caelestia's CLI shells out to. The package
  # wraps its *own* PATH, and a keybind runs in the user's environment — so
  # anything the CLI calls has to be here. gpu-screen-recorder is deliberately
  # absent as a home package: the CLI's own wrapper carries it, and
  # modules/features/recording supplies the setcap gsr-kms-server wrapper its
  # KMS capture needs. The CLI's gpu-screen-recorder follows this tree's
  # nixpkgs, so the recorder and the setcap server are the same version.
  #
  # ghostty is not listed: `programs.ghostty.enable` above supplies it, and the
  # package has exactly one owner.
  home.packages = with pkgs; [
    fuzzel # clipboard and emoji pickers
    libqalculate # qalc, the shell's calculator entry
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
