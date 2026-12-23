-- Sunflake's deltas from the Caelestia defaults (variables.lua), shallow-merged
-- over them by hyprland.lua. Everything that differs from upstream lives here,
-- so the ported files stay verbatim for re-syncs.
return {
  -- The dots' app table names foot, firefox and codium, none of which this
  -- tree installs; its `fileExplorer` and `audioSettings` already match. The
  -- current keybinds do not read these keys (they came from the dots'
  -- keybinds.lua, which was not ported), but keeping them truthful costs
  -- nothing and avoids a trap if one is wired.
  terminal = "ghostty",
  browser = "zen-beta",
  editor = "zeditor",
  fileExplorer = "thunar",
  audioSettings = "pwvucontrol",

  -- The dots' default is `systemctl suspend-then-hibernate`; this machine's
  -- power module has no hibernation configured (deep S3 only), so the
  -- hibernate half would fail after the suspend.
  sleepGestureCmd = "systemctl suspend",

  -- The dots assume `sweet-cursors`, which is not packaged here.
  -- `BreezeX-RosePine-Linux` is the dark variant; the package also ships
  -- `BreezeX-RosePineDawn-Linux` for the light scheme, but this table is
  -- static and the scheme is the CLI's to change, so one name only.
  --
  -- Installed in home/desktop.nix. 24px is what the package ships, so the
  -- dots' `cursorSize = 24` is left as it is rather than overridden.
  cursorTheme = "BreezeX-RosePine-Linux",

  -- The dots swipe the workspace with four fingers (`workspaceSwipeFingers` in
  -- variables.lua, read by hyprland/gestures.lua); three here, which is also
  -- the count the vertical park pair uses. That sharing is safe — Hyprland
  -- shadows a gesture only against one with the same finger count *and* axis —
  -- and it leaves four for the vertical fullscreen pair and the horizontal
  -- move gesture, which sit on different axes. Pinch is deliberately unused.
  -- The pad's three-finger tap is not a gesture at all (it is the middle
  -- button — a single tap is still a middle click, a double tap closes, see
  -- hyprland.lua), so it does not compete for the count; a three-finger tap
  -- that drifts sideways is a workspace swipe.
  workspaceSwipeFingers = 3,

  -- The dots round window corners at 15px; the shell's screen-edge frame is
  -- rounded to the same 10 (`border.rounding` in home/caelestia.nix), so the two
  -- carry one curve. Change one, change the other.
  --
  -- 10, not the 8 this carried before: geometry is in logical pixels and this
  -- panel runs at scale 1.6, so a logical value is only exact when it is a
  -- multiple of 0.625 (1 / 1.6). 8 lands on 12.8 device pixels — a corner whose
  -- arc cannot be drawn on the grid — where 10 lands on 16. The same
  -- arithmetic sets ghostty's padding in home/hyprland.nix. The values that
  -- were already multiples of 0.625 (gaps 5 and 10, the 20px workspace gap, the
  -- border's own 1px, which Hyprland snaps to 2 device pixels) are untouched.
  windowRounding = 10,
}
