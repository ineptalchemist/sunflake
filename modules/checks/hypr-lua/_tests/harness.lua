-- Loads the whole tree the way Hyprland would — against a stub `hl` — and
-- asserts that this repo's overrides reached it. Run by `checks.hypr-lua` from
-- a staged copy of `~/.config/hypr`; the fixtures live under `_tests/` so
-- import-tree does not read them as modules.
--
-- The stub: every index and call resolves to itself, so `hl.config({...})` and
-- any `hl.dsp.…` chain are silent no-ops. `config` is the one member that
-- records instead, so the override files can be asserted.
local recorded = {}
local stub
stub = setmetatable({}, {
  __index = function() return stub end,
  __call = function() return stub end,
})
stub.config = function(t) recorded[#recorded + 1] = t end
_G.hl = stub

dofile("hyprland.lua")
print("config loaded")

local vars = require("variables")
assert(vars.sleepGestureCmd == "systemctl suspend", "sleepGestureCmd override not applied")
assert(vars.cursorTheme == "BreezeX-RosePine-Linux", "cursorTheme override not applied")
assert(vars.windowRounding == 8, "windowRounding override not applied")
print("hypr-vars applied")

local smooth, alpha = false, false
for _, t in ipairs(recorded) do
  if t.input and t.input.emulate_discrete_scroll == 0 then
    smooth = true
  end
  if t.decoration and t.decoration.active_opacity == 0.95 and t.decoration.inactive_opacity == 0.95 then
    alpha = true
  end
end
assert(smooth, "emulate_discrete_scroll override not applied")
assert(alpha, "window opacity override not applied")
print("hypr-user applied")
