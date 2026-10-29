-- Loads the whole tree the way Hyprland would — against a stub `hl` — and
-- asserts that this repo's overrides reached it. Run by `checks.hypr-lua` from
-- a staged copy of `~/.config/hypr`; the fixtures live under `_tests/` so
-- import-tree does not read them as modules.
--
-- The stub: every index and call resolves to itself, so `hl.config({...})` and
-- any `hl.dsp.…` chain are silent no-ops. `config`, `gesture` and `bind` are
-- the members that record instead, so the override files can be asserted.
local recorded, gestures, binds = {}, {}, {}
local stub
stub = setmetatable({}, {
  __index = function() return stub end,
  __call = function() return stub end,
})
stub.config = function(t) recorded[#recorded + 1] = t end
stub.gesture = function(g) gestures[#gestures + 1] = g end
stub.bind = function(keys, _, opts)
  binds[#binds + 1] = { keys = keys, opts = opts }
  return stub
end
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

-- The pad's three-finger tap must stay unbound. libinput's tap map sends it as
-- the middle button, so a `mouse:274` bind turns the tap into that action (and
-- swallows the click, taking the groupbar's middle-click close with it); this
-- tree used to close the window that way and deliberately stopped.
for _, b in ipairs(binds) do
  assert(b.keys ~= "mouse:274", "the touchpad's middle button must not be bound")
end
print("no touchpad middle-button bind")
