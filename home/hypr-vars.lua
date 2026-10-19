-- Sunflake's deltas from the Caelestia defaults (variables.lua), shallow-merged
-- over them by hyprland.lua. Everything that differs from upstream lives here,
-- so the ported files stay verbatim for re-syncs.
return {
  -- The dots' default is `systemctl suspend-then-hibernate`; this machine's
  -- power module has no hibernation configured (deep S3 only), so the
  -- hibernate half would fail after the suspend.
  sleepGestureCmd = "systemctl suspend",

  -- The dots assume `sweet-cursors`; only Adwaita is installed here.
  cursorTheme = "Adwaita",

  -- The dots round window corners at 15px; the shell draws the border around
  -- every window at `border.rounding = 8` (home/caelestia.nix), so a window's
  -- own curve has to match or the border's corners do not sit on the window's.
  -- Change one, change the other.
  windowRounding = 8,
}
