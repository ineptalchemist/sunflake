-- Hyprland's entry config. This tree (home/hypr/ in sunflake) is deployed by
-- Home Manager; home/hyprland.nix explains the wiring and the ownership split.
--
-- The sibling modules — variables.lua, hyprland/*.lua, scheme/default.lua —
-- are from the Caelestia dots (github.com/caelestia-dots/caelestia, GPL-3.0-
-- only), synced at 639dd6e. They are kept verbatim except where a "sunflake
-- delta" comment marks a change, so upstream re-syncs stay mechanical. This
-- file is the sunflake-specific entry.
--
-- Lua because that is Hyprland 0.55's config language. API names come from
-- Hyprland 0.55.4's own example/hyprland.lua, and the Caelestia ones from the
-- dots' keybinds.lua and rules.lua — a guessed name does not error, it
-- silently does nothing.

local home = os.getenv("HOME")
local hypr = home .. "/.config/hypr"

-- The colours come from scheme/current.lua, which the caelestia CLI rewrites
-- on every scheme change and which is deliberately not in this tree. On a
-- machine that has never set a scheme it does not exist yet, so seed it from
-- the shipped default: variables.lua requires it unconditionally.
local function maybe_copy(src, dst)
  local out = io.open(dst)
  if out then
    out:close()
    return
  end

  local input = io.open(src, "r")
  if not input then return end

  out = io.open(dst, "w")
  if out then
    out:write(input:read("*a"))
    out:close()
  end
  input:close()
end

maybe_copy(hypr .. "/scheme/default.lua", hypr .. "/scheme/current.lua")

-- Sunflake's deltas from the defaults. The override file lives with the CLI's
-- config (hypr-vars.lua, deployed by home-manager); the merge is shallow, so
-- a key named there replaces the whole default value.
package.path = package.path .. ";" .. home .. "/.config/caelestia/?.lua"
local vars = require("variables")
local overrides = require("hypr-vars")
if type(overrides) == "table" then
  for k, v in pairs(overrides) do
    vars[k] = v
  end
end

-- Theming and behaviour, from the dots' modules: colours, rounding, blur and
-- shadow (which follow the scheme), the environment, input, animations and
-- gestures.
require("hyprland.env")
require("hyprland.general")
require("hyprland.decoration")
require("hyprland.group")
require("hyprland.misc")
require("hyprland.input")
require("hyprland.animations")
require("hyprland.gestures")

-- One output, preferred mode, auto position and scale. Multi-monitor
-- replaces this with one call per output.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-- Nothing is autostarted here: the session's services are systemd user
-- units on graphical-session.target, which UWSM brings up.

local mod = "SUPER"

-- Caelestia's surfaces, from the dots' rules.lua. Without these the shell
-- runs but draws oddly.
hl.layer_rule({ match = { namespace = "caelestia-(border-exclusion|area-picker)" }, no_anim = true })
hl.layer_rule({ match = { namespace = "caelestia-(drawers|background)" }, animation = "fade" })
hl.window_rule({ match = { class = "org.quickshell" }, opaque = true, float = true })

hl.layer_rule({ match = { namespace = "hyprpicker" }, animation = "fade" })
hl.layer_rule({ match = { namespace = "selection" }, animation = "fade" })

hl.bind(mod .. " + Return", hl.dsp.exec_cmd("ghostty"))
-- Zen, from home/browser.nix. The `-beta` suffix is Zen's release
-- channel, not a prerelease (`twilight` is the nightly).
hl.bind(mod .. " + B",      hl.dsp.exec_cmd("zen-beta"))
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

-- Three-finger tap, twice, closes the active window. A tap is not a gesture:
-- libinput's tap map turns 1/2/3 fingers into left/right/middle, so three
-- fingers arrive as the pad's middle button — and four fingers never arrive at
-- all (the map has three entries and drops the rest), which is why this is the
-- only spare tap. The bind is scoped to the pad.
--
-- The first tap is still a middle click: the dispatcher returns `pass_event`,
-- so Hyprland hands the button on to the window under the cursor. That keeps
-- the middle button (the pad's button area and anything that uses it) working;
-- only the second tap, the one that closes, is swallowed. Note that the first
-- tap is a real click: it can focus the window under the cursor, so a double
-- tap closes that window rather than whichever was focused before.
--
-- Hyprland has no double-click detection of its own, so this counts them: the
-- first tap arms a oneshot timer for the window, the second inside it closes
-- and disarms. A lone tap therefore only middle-clicks, and a slow second tap
-- just re-arms instead of closing. The state is plain Lua, reset on reload.
local tap_window_ms = 350
local tap_timer = nil

hl.bind("mouse:274", function()
  if tap_timer then
    tap_timer:set_enabled(false)
    tap_timer = nil
    hl.dispatch(hl.dsp.window.close())
    return
  end

  tap_timer = hl.timer(function()
    tap_timer = nil
  end, { timeout = tap_window_ms, type = "oneshot" })
  return { pass_event = true }
end, {
  -- `portable`'s LG Gram I2C touchpad (`hyprctl devices`); add other touchpad
  -- names to `list` if another laptop or external trackpad joins the fleet.
  device = { inclusive = true, list = { "pxic2642:00-04ca:00b1-touchpad" } },
})

-- The shell's interface. `caelestia:*` names are its global shortcuts
-- (from the dots' keybinds.lua); the keys are ours.
hl.bind(mod .. " + SUPER_L", hl.dsp.global("caelestia:launcher"), { release = true })
-- Upstream's default is the bare Super key on release; bound to a second,
-- ordinary key too, because a launcher is not something to be without.
hl.bind(mod .. " + R",       hl.dsp.global("caelestia:launcher"))

hl.bind(mod .. " + X",         hl.dsp.global("caelestia:session"))
hl.bind(mod .. " + N",         hl.dsp.global("caelestia:sidebar"))
hl.bind(mod .. " + SHIFT + N", hl.dsp.global("caelestia:clearNotifs"))
hl.bind(mod .. " + SHIFT + A", hl.dsp.global("caelestia:showall"))
-- Locked too: a dead lock client leaves the compositor holding the lock,
-- where only `locked` binds fire — this is how the restarted shell takes
-- the lock back (see misc:allow_session_lock_restore above).
hl.bind(mod .. " + L",         hl.dsp.global("caelestia:lock"), { locked = true })

-- The file manager, on the key the dots' own table gives it (`kbFileExplorer`
-- in variables.lua is SUPER + E). An ordinary command, like the CLI ones below.
hl.bind(mod .. " + E", hl.dsp.exec_cmd("thunar"))

-- CLI subcommands rather than shortcuts.
hl.bind(mod .. " + C", hl.dsp.exec_cmd("pkill fuzzel || caelestia clipboard"))
-- Delete from clipboard history. `caelestia clipboard --delete` opens the same
-- fuzzel picker in delete mode; the bind is the dots' `kbClipboardDel`.
hl.bind(mod .. " + ALT + V", hl.dsp.exec_cmd("caelestia clipboard --delete"))
-- The emoji picker, moved off SUPER + E to where that same table keeps it
-- (`kbEmoji`): the file manager took the key.
hl.bind(mod .. " + Period", hl.dsp.exec_cmd("pkill fuzzel || caelestia emoji -p"))
hl.bind("PRINT",       hl.dsp.exec_cmd("caelestia screenshot"))
-- Region screenshots go through the shell's own picker, not grim's `slurp`
-- invocation: `caelestia screenshot --region` calls `caelestia-shell ipc call
-- picker`, which is already on PATH. That is why the old `qs` deferral does
-- not apply to these two binds.
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd("caelestia screenshot --region slurp --freeze"))
hl.bind(mod .. " + SHIFT + ALT + S", hl.dsp.exec_cmd("caelestia screenshot --region slurp"))
-- Screen recording. `caelestia record` toggles start/stop; the CLI's wrapper
-- carries gpu-screen-recorder and modules/features/recording supplies the
-- setcap gsr-kms-server. Keys are the dots' kbRecord, kbRecordSound and
-- kbRecordRegion.
hl.bind("CTRL + ALT + R", hl.dsp.exec_cmd("caelestia record"))
hl.bind(mod .. " + ALT + R", hl.dsp.exec_cmd("caelestia record --sound"))
hl.bind(mod .. " + SHIFT + ALT + R", hl.dsp.exec_cmd("caelestia record --region slurp"))
hl.bind(mod .. " + SHIFT + P", hl.dsp.exec_cmd("hyprpicker -a"))

-- Push-to-talk local voice-to-text (voxtype daemon managed by Home Manager).
hl.bind(mod .. " + D", hl.dsp.exec_cmd("voxtype record start"))
hl.bind(mod .. " + D", hl.dsp.exec_cmd("voxtype record stop"), { release = true })

-- Restart via systemd, which is how the shell runs here — not the dots'
-- `qs -c caelestia kill`, which would need `qs` on the user's PATH.
hl.bind(mod .. " + CTRL + SHIFT + R", hl.dsp.exec_cmd("systemctl --user restart caelestia"))

-- Hardware keys; `locked` so they work on the lock screen. Volume goes
-- straight to PipeWire via wpctl, as the dots do.
hl.bind("XF86MonBrightnessUp",   hl.dsp.global("caelestia:brightnessUp"),   { locked = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.global("caelestia:brightnessDown"), { locked = true })

hl.bind("XF86AudioPlay",  hl.dsp.global("caelestia:mediaToggle"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.global("caelestia:mediaToggle"), { locked = true })
hl.bind("XF86AudioNext",  hl.dsp.global("caelestia:mediaNext"),   { locked = true })
hl.bind("XF86AudioPrev",  hl.dsp.global("caelestia:mediaPrev"),   { locked = true })
hl.bind("XF86AudioStop",  hl.dsp.global("caelestia:mediaStop"),   { locked = true })

hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
hl.bind("XF86AudioRaiseVolume",
  hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+"),
  { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",
  hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
  { locked = true, repeating = true })

-- Deliberately not wired:
--   * clipboard-paste-latest — ydotool and its root daemon.

-- Loaded last, as upstream intends: sunflake's overrides for options the dots
-- do not expose as variables. See hypr-user.lua in the repo.
require("hypr-user")
