-- Loads the whole tree the way Hyprland would — against a stub `hl` — and
-- asserts that this repo's overrides reached it. Run by `checks.hypr-lua` from
-- a staged copy of `~/.config/hypr`; the fixtures live under `_tests/` so
-- import-tree does not read them as modules.
--
-- The stub: every index and call resolves to itself, so `hl.config({...})` and
-- any `hl.dsp.…` chain are silent no-ops. `config`, `gesture`, `bind` and
-- `dispatch` are the members that record instead, so the override files can be
-- asserted.
local recorded, gestures, binds, dispatches = {}, {}, {}, {}
local stub
stub = setmetatable({}, {
  __index = function() return stub end,
  __call = function() return stub end,
})
stub.config = function(t) recorded[#recorded + 1] = t end
stub.gesture = function(g) gestures[#gestures + 1] = g end
stub.bind = function(keys, dispatcher, opts)
  binds[#binds + 1] = { keys = keys, dispatcher = dispatcher, opts = opts }
  return stub
end
stub.dispatch = function(d) dispatches[#dispatches + 1] = d end
_G.hl = stub

dofile("hyprland.lua")
print("config loaded")

local vars = require("variables")
assert(vars.sleepGestureCmd == "systemctl suspend", "sleepGestureCmd override not applied")
assert(vars.cursorTheme == "BreezeX-RosePine-Linux", "cursorTheme override not applied")
assert(vars.windowRounding == 10, "windowRounding override not applied")
print("hypr-vars applied")

-- The two horizontal gestures share an axis, so their finger counts depend on
-- each other: the workspace swipe is the dots' gesture on a count ours
-- (hypr-vars.lua overrides workspaceSwipeFingers), and this tree's move gesture
-- only fits at four because of it. Asserted here rather than in
-- gesture-test.lua, which loads gestures.lua without the override and so
-- records both on 4-horizontal — a collision the real compositor would shadow
-- and neither stub can model.
local workspace_swipe, move_gesture = false, false
for _, g in ipairs(gestures) do
  if g.direction == "horizontal" then
    if g.fingers == 3 and g.action == "workspace" then workspace_swipe = true end
    if g.fingers == 4 and g.action == "move" then move_gesture = true end
  end
end
assert(workspace_swipe, "the workspace swipe is not on three fingers")
assert(move_gesture, "the move gesture is not on four fingers")
print("horizontal gestures: workspace swipe on three, move on four")

local smooth, alpha = false, false
for _, t in ipairs(recorded) do
  if t.input and t.input.emulate_discrete_scroll == 0 then
    smooth = true
  end
  if t.decoration and t.decoration.active_opacity == 0.90 and t.decoration.inactive_opacity == 0.85 then
    alpha = true
  end
end
assert(smooth, "emulate_discrete_scroll override not applied")
assert(alpha, "window opacity override not applied")
print("hypr-user applied")

-- The pad's three-finger tap is a double-tap close (hyprland.lua): libinput
-- sends the tap as the middle button, so the bind must exist, be scoped to the
-- pad, and close only on the second tap inside the window. The first tap is
-- still a middle click (it asks for `pass_event`); only the closing tap is
-- swallowed.
local tap
for _, b in ipairs(binds) do
  if b.keys == "mouse:274" then tap = b end
end
assert(tap, "the touchpad's middle button must be bound for the double tap")
assert(tap.opts and tap.opts.device and tap.opts.device.inclusive, "the tap bind must be device-scoped")
assert(tap.opts.device.list and #tap.opts.device.list > 0, "the tap bind must name the pad")
assert(not tap.opts.non_consuming, "only the closing tap may be swallowed")
assert(type(tap.dispatcher) == "function", "the tap bind must count taps itself")

assert(#dispatches == 0, "loading the config must not dispatch anything")
local arm = tap.dispatcher()
assert(type(arm) == "table" and arm.pass_event, "the first tap must still middle-click")
assert(#dispatches == 0, "a single tap must not close")
local close = tap.dispatcher()
assert(type(close) ~= "table" or not close.pass_event, "the closing tap must be swallowed")
assert(#dispatches == 1, "a double tap must close once")
tap.dispatcher()
assert(#dispatches == 1, "the tap after a pair starts a new one")
tap.dispatcher()
assert(#dispatches == 2, "the next pair must close again")
print("three-finger double tap closes; a single tap middle-clicks")
