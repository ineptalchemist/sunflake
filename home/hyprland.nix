# Hyprland: the compositor's configuration, at the user level.
#
# The compositor itself is enabled system-side in modules/features/hyprland;
# this file is the session it runs.
#
# Written in Lua, which is Hyprland 0.55's config language and home-manager's
# default at `home.stateVersion = "26.05"` — set explicitly below so that a
# future stateVersion bump cannot silently change the format under us.
#
# Every API call below is taken from Hyprland 0.55.4's own
# `example/hyprland.lua` and its dispatcher bindings, not from memory: the
# namespacing (`hl.dsp.window.close` vs `hl.dsp.focus`), the
# `hl.dsp.window.fullscreen({ action = ... })` argument shape, and the
# `{ mouse = true }` third argument on mouse bindings were all read off the
# source. Guessing these would produce a config that fails to load.
{ pkgs, ... }:
let
  # A session needs a terminal to be usable. This one is a placeholder for
  # whichever you prefer (kitty, foot, alacritty) — change this and the package
  # below together.
  terminal = "ghostty";
in
{
  home.packages = [ pkgs.ghostty ];

  wayland.windowManager.hyprland = {
    enable = true;

    configType = "lua";

    # UWSM owns the session, so home-manager's own systemd integration must be
    # off — the two would both try to start a session target. What it would
    # otherwise do is start `hyprland-session.target` and import
    # WAYLAND_DISPLAY, HYPRLAND_INSTANCE_SIGNATURE, XDG_CURRENT_DESKTOP and
    # friends into the systemd/D-Bus user environment; UWSM does the equivalent
    # itself, which is its entire purpose.
    #
    # This is the first thing to flip back to true if the shell starts but
    # cannot see the compositor.
    systemd.enable = false;

    # Everything else is written literally rather than through the declarative
    # `settings` option: the Lua API is call-shaped
    # (`hl.bind(key, hl.dsp.window.close())`), and mirroring upstream's example
    # is less error-prone than composing raw Lua through `mkLuaInline`.
    extraConfig = ''
      -- One output, preferred mode, auto position and scale. A multi-monitor
      -- setup replaces this with one hl.monitor call per output.
      hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

      hl.env("XCURSOR_SIZE", "24")
      hl.env("HYPRCURSOR_SIZE", "24")

      hl.config({
        general = {
          gaps_in = 5,
          gaps_out = 10,
          border_size = 2,
        },
      })

      -- Nothing is autostarted from here, on purpose. The session's services —
      -- the desktop shell, the polkit agent, clipboard history — are systemd
      -- user units bound to graphical-session.target, which UWSM brings up.
      -- `hl.on("hyprland.start", function() ... end)` is the hook if something
      -- ever does need launching from the compositor itself.

      local mod = "SUPER"

      hl.bind(mod .. " + Return", hl.dsp.exec_cmd("${terminal}"))
      hl.bind(mod .. " + Q",      hl.dsp.window.close())
      hl.bind(mod .. " + V",      hl.dsp.window.float({ action = "toggle" }))
      hl.bind(mod .. " + F",      hl.dsp.window.fullscreen({ action = "toggle" }))
      hl.bind(mod .. " + P",      hl.dsp.window.pseudo())

      hl.bind(mod .. " + left",  hl.dsp.focus({ direction = "left" }))
      hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }))
      hl.bind(mod .. " + up",    hl.dsp.focus({ direction = "up" }))
      hl.bind(mod .. " + down",  hl.dsp.focus({ direction = "down" }))

      for i = 1, 5 do
        hl.bind(mod .. " + " .. i,         hl.dsp.focus({ workspace = i }))
        hl.bind(mod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
      end

      -- The third argument is what makes these mouse bindings.
      hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
      hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

      -- Deliberately not wired yet, both needing Caelestia's own interfaces:
      --   * the launcher, notification and clipboard shortcuts, which the shell
      --     exposes as Hyprland global shortcuts;
      --   * the layer rules the Caelestia dots apply to its surfaces
      --     (namespace = "caelestia-*"), which live in the dots we are not
      --     vendoring.
      -- The shell runs without them; it may not look or feel right.
    '';
  };
}
