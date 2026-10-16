# Hyprland: the compositor's configuration, at the user level.
#
# The compositor itself is enabled system-side in modules/features/hyprland;
# this file is the session it runs.
#
# Written in Lua, which is Hyprland 0.55's config language and home-manager's
# default at `home.stateVersion = "26.05"` — set explicitly in the module below
# so that a future stateVersion bump cannot silently change the format under us.
#
# Every API call here was read off Hyprland 0.55.4's own `example/hyprland.lua`
# and dispatcher bindings, and everything Caelestia-specific off the dots'
# `hypr/hyprland/keybinds.lua` and `rules.lua`. Neither was recalled: a guessed
# dispatcher or shortcut name is a config that fails to load, or a binding that
# silently does nothing.
{ pkgs, ... }:
let
  terminal = "ghostty";
in
{
  # A session needs a terminal, and a terminal alone is not enough for the
  # shell's features to work.
  #
  # The Caelestia package wraps its *own* PATH with some of these, but a
  # keybind runs in the user's session environment, not the shell's — so
  # anything the CLI shells out to has to be on the user's PATH. That list was
  # read from the CLI's source: slurp, grim, swappy, wl-copy, cliphist, fuzzel,
  # notify-send, gpu-screen-recorder. `wl-copy` and `cliphist` already come from
  # the system layer and home-manager's cliphist service.
  #
  # `gpu-screen-recorder` is deliberately absent: it is only for
  # `caelestia record`, it is a large package, and recording is not something
  # to add on speculation. Add it when recording is actually wanted.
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

    # Written literally rather than through the declarative `settings` option:
    # the Lua API is call-shaped (`hl.bind(key, hl.dsp.window.close())`), and
    # mirroring upstream's example is less error-prone than composing raw Lua
    # through `mkLuaInline`.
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

      -------------------------------
      ---- Caelestia's own rules ----
      -------------------------------
      -- Taken from the dots' hypr/hyprland/rules.lua. Its own surfaces need
      -- these to animate correctly; without them the shell runs but draws
      -- oddly.

      hl.layer_rule({ match = { namespace = "caelestia-(border-exclusion|area-picker)" }, no_anim = true })
      hl.layer_rule({ match = { namespace = "caelestia-(drawers|background)" }, animation = "fade" })

      -- The shell's own windows are opaque and floating.
      hl.window_rule({ match = { class = "org.quickshell" }, opaque = true, float = true })

      -- Fade the tools this config installs, rather than letting them pop.
      hl.layer_rule({ match = { namespace = "hyprpicker" }, animation = "fade" })
      hl.layer_rule({ match = { namespace = "selection" }, animation = "fade" })

      ------------------
      ---- Keybinds ----
      ------------------
      -- Window management.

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

      hl.bind(mod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }))
      hl.bind(mod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
      hl.bind(mod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))
      hl.bind(mod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))

      -- The third argument is what makes these mouse bindings.
      hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
      hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

      -- The shell's interface. The `caelestia:*` names are its global
      -- shortcuts, taken from the dots' keybinds.lua; the *keys* chosen here
      -- are ours, because we are not vendoring their variables.lua.

      hl.bind(mod .. " + SUPER_L", hl.dsp.global("caelestia:launcher"), { release = true })
      -- Upstream's default is the bare Super key on release. Also bound to a
      -- second, ordinary key: a launcher is not something to be without on a
      -- first boot, when a binding that needs release semantics may not fire.
      hl.bind(mod .. " + R",       hl.dsp.global("caelestia:launcher"))

      hl.bind(mod .. " + X",           hl.dsp.global("caelestia:session"))
      hl.bind(mod .. " + N",           hl.dsp.global("caelestia:sidebar"))
      hl.bind(mod .. " + SHIFT + N",   hl.dsp.global("caelestia:clearNotifs"))
      hl.bind(mod .. " + SHIFT + A",   hl.dsp.global("caelestia:showall"))
      hl.bind(mod .. " + L",           hl.dsp.global("caelestia:lock"))

      -- Shell utilities that are CLI subcommands rather than shortcuts.
      hl.bind(mod .. " + C", hl.dsp.exec_cmd("pkill fuzzel || caelestia clipboard"))
      hl.bind(mod .. " + E", hl.dsp.exec_cmd("pkill fuzzel || caelestia emoji -p"))
      hl.bind("PRINT",       hl.dsp.exec_cmd("caelestia screenshot"))
      hl.bind(mod .. " + SHIFT + P", hl.dsp.exec_cmd("hyprpicker -a"))

      -- Restarting the shell is a systemd operation here, because that is how
      -- it runs — not `qs -c caelestia kill`, which is how the dots do it and
      -- would need `qs` on the user's PATH.
      hl.bind(mod .. " + CTRL + SHIFT + R", hl.dsp.exec_cmd("systemctl --user restart caelestia"))

      -- Hardware keys. `locked` so they keep working on the lock screen.
      hl.bind("XF86MonBrightnessUp",   hl.dsp.global("caelestia:brightnessUp"),   { locked = true })
      hl.bind("XF86MonBrightnessDown", hl.dsp.global("caelestia:brightnessDown"), { locked = true })

      hl.bind("XF86AudioPlay",  hl.dsp.global("caelestia:mediaToggle"), { locked = true })
      hl.bind("XF86AudioPause", hl.dsp.global("caelestia:mediaToggle"), { locked = true })
      hl.bind("XF86AudioNext",  hl.dsp.global("caelestia:mediaNext"),   { locked = true })
      hl.bind("XF86AudioPrev",  hl.dsp.global("caelestia:mediaPrev"),   { locked = true })
      hl.bind("XF86AudioStop",  hl.dsp.global("caelestia:mediaStop"),   { locked = true })

      -- Volume goes straight to PipeWire via wpctl rather than through the
      -- shell, which is what the dots do too.
      hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
      hl.bind("XF86AudioRaiseVolume",
        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+"),
        { locked = true, repeating = true })
      hl.bind("XF86AudioLowerVolume",
        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
        { locked = true, repeating = true })

      -- Deliberately not wired:
      --   * `caelestia record` (needs gpu-screen-recorder, see home.packages);
      --   * the clipboard-paste-latest binding (needs ydotool and its root
      --     daemon);
      --   * the dots' `special:*` workspace rules, which map *your* apps to the
      --     shell's panels — a preference, not a requirement. The shell toggles
      --     those workspaces itself;
      --   * the shell's *interactive* region picker: `caelestia screenshot -r
      --     slurp` calls `qs -c caelestia ipc call picker …`, and `qs` is
      --     Quickshell's CLI, which the shell package keeps inside its own
      --     wrapped PATH rather than the user's. Pulling in a separate `qs`
      --     from nixpkgs would be 0.3.0 against the shell's 0.3.2 — exactly the
      --     mismatch the caelestia input's `follows` exists to remove. PRINT
      --     above is unaffected: reading screenshot.py, the fullscreen path
      --     uses grim, wl-copy and notify-send and only the interactive-region
      --     branch reaches for `qs`.
    '';
  };
}
