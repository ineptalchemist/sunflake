-- Drives the gesture actions with fake windows: stubs the `hl` API, loads
-- gestures.lua, and calls the registered action functions directly. Run by
-- `checks.hypr-lua` from a staged copy of `~/.config/hypr`.
--
-- The move dispatcher mutates a window's workspace, so `is_parked` behaves like
-- the real thing and the park/recall paths can be exercised end to end. This is
-- the concrete form of "the sandbox cannot dispatch a gesture": the action is
-- plain Lua, so it can be called.
local gestures, dispatched = {}, {}

local function win(id, wsname, wsid)
  return { stable_id = id, workspace = { id = wsid, name = wsname } }
end

local active_ws = { id = 1, name = "1" }
local windows, active_win

_G.hl = {
  config = function() end,
  gesture = function(g) gestures[#gestures + 1] = g end,
  get_active_window = function() return active_win end,
  get_active_workspace = function() return active_ws end,
  get_windows = function() return windows end,
  dispatch = function(d) dispatched[#dispatched + 1] = d end,
  dsp = {
    focus = function(args) return { name = "focus", args = args } end,
    window = {
      close = function(args) return { name = "close", args = args or {} } end,
      fullscreen = function(args) return { name = "fullscreen", args = args } end,
      move = function(args)
        if args.window and args.workspace then
          if args.workspace == "special:minimized" then
            args.window.workspace = { id = 99, name = "special:minimized" }
          elseif args.workspace == "e+0" then
            args.window.workspace = { id = active_ws.id, name = active_ws.name }
          end
        end
        return { name = "move", args = args }
      end,
      bring_to_top = function(args) return { name = "bring_to_top", args = args } end,
    },
  },
}

dofile("hyprland/gestures.lua")

local function find(fingers, direction)
  for _, g in ipairs(gestures) do
    if g.fingers == fingers and g.direction == direction then return g end
  end
end

local three_down = assert(find(3, "down"), "no 3-finger down gesture")
local three_up = assert(find(3, "up"), "no 3-finger up gesture")
local four_down = assert(find(4, "down"), "no 4-finger down gesture")
local four_up = assert(find(4, "up"), "no 4-finger up gesture")
for _, g in ipairs(gestures) do
  assert(not g.direction:find("pinch"), "pinch must do nothing; found a " .. g.direction .. " gesture")
end

local function assert_dispatched(expected)
  assert(#dispatched == #expected, ("expected %d dispatches, got %d"):format(#expected, #dispatched))
  for i, e in ipairs(expected) do
    local d = dispatched[i]
    assert(d.name == e[1], ("dispatch %d: expected %s, got %s"):format(i, e[1], d.name))
    if e[2] then
      assert(d.args.window == e[2], ("dispatch %d: wrong window"):format(i))
    end
    if e[3] then
      assert(d.args.workspace == e[3],
        ("dispatch %d: expected workspace %s, got %s"):format(i, e[3], tostring(d.args.workspace)))
    end
  end
end

local w1 = win(1, "1", 1)
local w2 = win(2, "1", 1)

-- 1. three down parks; three up recalls, most recent first
windows = { w1, w2 }
active_win = w1
three_down.action()
assert_dispatched({ { "move", w1, "special:minimized" } })
active_win = w2
dispatched = {}
three_down.action()
assert_dispatched({ { "move", w2, "special:minimized" } })
dispatched = {}
three_up.action()
assert_dispatched({ { "move", w2, "e+0" }, { "bring_to_top", w2 }, { "focus", w2 } })
dispatched = {}
three_up.action()
assert_dispatched({ { "move", w1, "e+0" }, { "bring_to_top", w1 }, { "focus", w1 } })
print("3-down parks, 3-up recalls most recent first: ok")

-- 2. a parked window that closed is dropped; nothing parked is a no-op
active_win = w1
dispatched = {}
three_down.action() -- parks w1
windows = {}        -- ...and it closes
three_up.action()
assert(#dispatched == 1, "only the park dispatch is expected")
dispatched = {}
three_up.action()
assert(#dispatched == 0, "3-up with nothing parked must do nothing")
print("closed windows are dropped; nothing parked is a no-op: ok")

-- 3. four down fullscreens the active window, one way: mode "fullscreen",
-- action "set", never a toggle
active_win = w1
dispatched = {}
four_down.action()
assert(#dispatched == 1, ("expected 1 dispatch, got %d"):format(#dispatched))
local fs = dispatched[1]
assert(fs.name == "fullscreen", "4-down must dispatch fullscreen, got " .. fs.name)
assert(fs.args.mode == "fullscreen", "4-down must be fullscreen, not maximize")
assert(fs.args.action == "set", "4-down must be one way, not a toggle")
print("4-down fullscreens the active window, one way: ok")

-- 4. with no active window it is a no-op
active_win = nil
dispatched = {}
four_down.action()
assert(#dispatched == 0, "4-down with no active window must do nothing")
print("4-down with no active window: ok")

-- 5. four up comes back out of fullscreen — unset on the "fullscreen" mode,
-- never a toggle of some other state
w1.workspace = { id = 1, name = "1" }
windows = { w1 }
active_win = w1
dispatched = {}
four_up.action()
assert(#dispatched == 1, ("expected 1 dispatch, got %d"):format(#dispatched))
local out = dispatched[1]
assert(out.name == "fullscreen", "4-up must dispatch fullscreen, got " .. out.name)
assert(out.args.mode == "fullscreen", "4-up must target the fullscreen mode")
assert(out.args.action == "unset", "4-up must unset, not toggle")
print("4-up leaves fullscreen, one way: ok")

-- 6. with no active window it is a no-op
active_win = nil
dispatched = {}
four_up.action()
assert(#dispatched == 0, "4-up with no active window must do nothing")
print("4-up with no active window: ok")
