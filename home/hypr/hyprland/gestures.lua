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
-- four-finger down swipe. Here the four vertical swipes park windows instead:
--
--   * three down: the active window;
--   * three up:   the most recently parked window back — to the top, focused;
--   * four down:  everything on the current workspace;
--   * four up:    everything parked, back.
--
-- Hyprland 0.55 has no minimize dispatcher (checked against its Lua stubs and
-- the live API), so "park" means a dedicated special workspace: out of the
-- way, and recoverable through these gestures (or by toggling
-- `special:minimized` directly).
local minimize_ws = "special:minimized"

-- Parking order, most recent last. Ids, not window objects: a reload re-runs
-- this config and clears the table, and an id that no longer resolves (the
-- window closed) is simply skipped. The four-finger gestures do not depend on
-- this table — they scan the workspace — so nothing becomes unreachable when
-- it is reset.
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

-- Four fingers down: park everything on the current workspace.
hl.gesture({
    fingers   = vars.gestureFingersMore,
    direction = "down",
    action    = function()
        local active = hl.get_active_workspace()
        if not active then return end

        for _, win in ipairs(windows()) do
            if win.workspace and win.workspace.id == active.id then
                park(win)
            end
        end
    end,
})

-- Four fingers up: bring everything parked back. Move only — showing the
-- desktop back should not steal focus.
hl.gesture({
    fingers   = vars.gestureFingersMore,
    direction = "up",
    action    = function()
        local restored = false
        for _, win in ipairs(windows()) do
            if is_parked(win) then
                return_to_workspace(win)
                restored = true
            end
        end

        if restored then
            parked_order = {}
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
