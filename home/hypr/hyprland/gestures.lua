local vars = require("variables")
local fn   = require("utils.functions")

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
-- four-finger down swipe. Here the vertical swipes park windows instead:
--
--   * three down: the active window;
--   * three up:   the most recently parked window comes back and takes focus;
--   * four down:  everything on the current workspace, or all of it back.
--
-- Hyprland 0.55 has no minimize dispatcher (checked against its Lua stubs and
-- the live API), so "park" means a dedicated special workspace: out of the
-- way, and recoverable through these gestures (or by toggling
-- `special:minimized` directly).
local minimize_ws = "special:minimized"

-- Parking order, most recent last. Ids, not window objects: a reload re-runs
-- this config and clears the table, and an id that no longer resolves (the
-- window closed) is simply skipped. The four-finger restore does not depend on
-- this table — it scans the workspace — so nothing becomes unreachable when it
-- is reset.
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

-- Three fingers down: the active window.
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

-- Four fingers down: park everything on the current workspace, or bring it all
-- back — a show-desktop toggle, so the gesture is its own way home.
hl.gesture({
    fingers   = vars.gestureFingersMore,
    direction = "down",
    action    = function()
        local parked = {}
        for _, win in ipairs(windows()) do
            if is_parked(win) then
                parked[#parked + 1] = win
            end
        end

        if #parked > 0 then
            for _, win in ipairs(parked) do
                return_to_workspace(win)
            end
            parked_order = {}
            return
        end

        local active = hl.get_active_workspace()
        if not active then return end

        for _, win in ipairs(windows()) do
            if win.workspace and win.workspace.id == active.id then
                park(win)
            end
        end
    end,
})
