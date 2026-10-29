local vars = require("variables")
-- sunflake delta: upstream requires `utils.functions` here for its
-- special-workspace toggle, which the park gestures below replace. Dropped:
-- nothing in this file calls into utils/ any more; it stays for re-sync.

hl.config({
    gestures = {
        workspace_swipe_distance                 = 700,
        workspace_swipe_cancel_ratio             = 0.15,
        workspace_swipe_min_speed_to_force       = 5,
        workspace_swipe_direction_lock           = true,
        workspace_swipe_direction_lock_threshold = 10,
        workspace_swipe_create_new               = true,
    },
})

hl.gesture({ fingers = vars.workspaceSwipeFingers, direction = "horizontal", action = "workspace" })

-- sunflake delta: upstream toggles the special workspace on a three-finger
-- down swipe, shows it on a three-finger up swipe, and suspends on a
-- four-finger down swipe. Here the vertical swipes do something else:
--
--   * three down: park the active window;
--   * three up:   the most recently parked window back — to the top, focused;
--   * four down:  close the active window;
--   * four up:    give it an empty workspace of its own (see below);
--   * three pinch, fingers apart: fullscreen it;
--   * three pinch, fingers together: come back out of fullscreen.
--
-- Hyprland 0.55 has no minimize dispatcher (checked against its Lua stubs and
-- the live API), so "park" means a dedicated special workspace: out of the
-- way, and recoverable through these gestures (or by toggling
-- `special:minimized` directly).
local minimize_ws = "special:minimized"

-- Parking order, most recent last. Ids, not window objects: a reload re-runs
-- this config and clears the table, and an id that no longer resolves (the
-- window closed) is simply skipped. Nothing is stranded when it resets: the
-- three-finger up swipe falls back to scanning what is still parked, so a
-- reload at worst costs the recall order, never the windows.
local parked_order = {}

local function windows()
    return hl.get_windows() or {}
end

local function find_window(id)
    for _, win in ipairs(windows()) do
        if win.stable_id == id then
            return win
        end
    end
end

local function is_parked(win)
    return win.workspace ~= nil and win.workspace.name == minimize_ws
end

local function return_to_workspace(win)
    hl.dispatch(hl.dsp.window.move({ window = win, workspace = "e+0", follow = false }))
end

local function park(win)
    hl.dispatch(hl.dsp.window.move({ window = win, workspace = minimize_ws, follow = false }))
    parked_order[#parked_order + 1] = win.stable_id
end

local function raise(win)
    if is_parked(win) then
        return_to_workspace(win)
    end
    hl.dispatch(hl.dsp.window.bring_to_top({ window = win }))
    hl.dispatch(hl.dsp.focus({ window = win }))
end

-- Three fingers down: park the active window.
hl.gesture({
    fingers   = vars.gestureFingers,
    direction = "down",
    action    = function()
        local win = hl.get_active_window()
        if win then
            park(win)
        end
    end,
})

-- Three fingers up: raise the last window parked. Ids that no longer resolve
-- are dropped; if the table is empty — after a reload, say — fall back to
-- whatever is still parked, so the gesture is never a dead end.
hl.gesture({
    fingers   = vars.gestureFingers,
    direction = "up",
    action    = function()
        while #parked_order > 0 do
            local win = find_window(table.remove(parked_order))
            if win then
                raise(win)
                return
            end
        end

        for _, win in ipairs(windows()) do
            if is_parked(win) then
                raise(win)
                return
            end
        end
    end,
})

-- Four fingers down: close the active window. The swipe form of `SUPER + Q`;
-- like every gesture here it acts on the focused window, wherever the cursor
-- is. Guarded so an empty workspace is a no-op rather than a dispatcher with
-- nothing to close.
hl.gesture({
    fingers   = vars.gestureFingersMore,
    direction = "down",
    action    = function()
        if hl.get_active_window() then
            hl.dispatch(hl.dsp.window.close())
        end
    end,
})

-- Four fingers up: give the active window a workspace of its own. `emptyn` is
-- Hyprland's next-available-empty workspace — created when none exists — and
-- `follow = true` takes the focus there, so the window ends up alone on
-- screen: the working area, the gaps and the border, without a fullscreen
-- state to escape. A window already alone on its workspace is a no-op; it
-- owns that workspace as it is. One way: the window leaves its old workspace
-- and nothing here brings it back.
hl.gesture({
    fingers   = vars.gestureFingersMore,
    direction = "up",
    action    = function()
        local win = hl.get_active_window()
        local active = hl.get_active_workspace()
        if not win or not active then return end

        local sharing = false
        for _, other in ipairs(windows()) do
            if other.stable_id ~= win.stable_id and other.workspace and other.workspace.id == active.id then
                sharing = true
                break
            end
        end

        if sharing then
            hl.dispatch(hl.dsp.window.move({ window = win, workspace = "emptyn", follow = true }))
        end
    end,
})

-- Three fingers, pinched apart: fullscreen the active window. Hyprland's
-- direction names run the other way round from the hand — `pinchin` is the
-- parser's alias for "zoomin" and is what a spread is (pinch scale > 1),
-- while `pinchout`/zoomout is the squeeze. `mode = "fullscreen"` is the real
-- thing, gaps and the shell's band gone; `set`, not `toggle`, so the way out
-- is `SUPER + F` or the squeeze below. Pinch is its own axis, so this does not
-- shadow the three-finger horizontal workspace swipe or the vertical park
-- pair; only the two directional names are registered, since a `pinch` (any
-- pinch) would shadow both.
hl.gesture({
    fingers   = vars.gestureFingers,
    direction = "pinchin",
    action    = function()
        if hl.get_active_window() then
            hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "set" }))
        end
    end,
})

-- Three fingers, pinched together: leave fullscreen. `unset` with mode
-- "fullscreen" only acts when the window is in that mode — Hyprland's
-- `dsp_fullscreenWindowWithAction` no-ops otherwise — so it pairs with the
-- spread and leaves a tiled or maximized window alone. `SUPER + F` stays the
-- ordinary toggle.
hl.gesture({
    fingers   = vars.gestureFingers,
    direction = "pinchout",
    action    = function()
        if hl.get_active_window() then
            hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "unset" }))
        end
    end,
})

-- Four fingers left/right: move the focused window one place that way. The
-- native move gesture takes its direction from the swipe itself, so one
-- registration covers both swipes — it is the swipe form of
-- `MOD + SHIFT + left/right` in hyprland.lua. Tiled windows follow the fingers
-- and settle into the neighbouring slot; a floating window is dragged instead.
-- Four fingers is the only count free for a horizontal gesture: three is the
-- workspace swipe at the top of this file, and Hyprland shadows a gesture
-- against another on the same finger count and axis, so if that swipe ever
-- returns to four (workspaceSwipeFingers in hypr-vars.lua) this one silently
-- stops registering — `hyprctl configerrors` is where that shows.
hl.gesture({ fingers = vars.gestureFingersMore, direction = "horizontal", action = "move" })
