-- Overrides for things the dots do not expose as variables in variables.lua.
-- The entry requires this after every module, as upstream intends, so it can
-- override anything.

-- Touchpad scrolling without this is quantized into wheel-step jumps
-- (emulate_discrete_scroll defaults to 1); 0 gives smooth, per-pixel movement
-- instead. Tuned live on portable, 2026-10-18, and kept.
hl.config({
  input = {
    emulate_discrete_scroll = 0,
  },
})
