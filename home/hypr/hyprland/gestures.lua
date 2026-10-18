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
hl.gesture({ fingers = vars.gestureFingers, direction = "up", action = "special", workspace_name = "special" })

-- sunflake delta: upstream toggles the special workspace on a three-finger
-- down swipe and suspends on a four-finger one. Hyprland 0.55 has no minimize
-- dispatcher (checked against its Lua stubs and the live API), so "minimize"
-- here means parking the window on a dedicated special workspace: out of the
-- way, and recoverable with the four-finger toggle below or by toggling
-- `special:minimized` directly.
local minimize_ws = "special:minimized"

-- Three fingers down: the active window.
hl.gesture({
    fingers   = vars.gestureFingers,
    direction = "down",
    action    = function()
        local win = hl.get_active_window()
        if win then
            hl.dispatch(hl.dsp.window.move({ window = win, workspace = minimize_ws, follow = false }))
        end
    end,
})

-- Four fingers down: everything on the current workspace — or, if anything is
-- already parked, bring it back. A show-desktop toggle, so the gesture is its
-- own way home.
hl.gesture({
    fingers   = vars.gestureFingersMore,
    direction = "down",
    action    = function()
        local parked = {}
        for _, win in ipairs(hl.get_windows() or {}) do
            if win.workspace and win.workspace.name == minimize_ws then
                parked[#parked + 1] = win
            end
        end

        if #parked > 0 then
            for _, win in ipairs(parked) do
                hl.dispatch(hl.dsp.window.move({ window = win, workspace = "e+0", follow = false }))
            end
            return
        end

        local active = hl.get_active_workspace()
        if not active then return end

        for _, win in ipairs(hl.get_windows() or {}) do
            if win.workspace and win.workspace.id == active.id then
                hl.dispatch(hl.dsp.window.move({ window = win, workspace = minimize_ws, follow = false }))
            end
        end
    end,
})
