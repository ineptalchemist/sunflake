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

  -- Window transparency. The dots declare `windowOpacity = 0.95` in
  -- variables.lua but never read it — their rules.lua did, and that file was
  -- not ported into this tree — so the value sat unused and every window was
  -- opaque. This is where it takes effect, as the two decoration keys it
  -- actually maps to.
  --
  -- Not `general:window_opacity`: that option does not exist in 0.55, and
  -- `hl.window_rule` has no per-window `opacity` field either, so focused and
  -- unfocused are the only granularity on offer.
  --
  -- Composes with decoration.lua's `blur.ignore_opacity = true`, which is what
  -- lets the blur behind these windows show through the alpha.
  --
  -- Both are sunflake deltas below the dots' 0.95: the windows sit slightly
  -- translucent, and unfocused ones a touch further back than focused ones.
  decoration = {
    active_opacity   = 0.90,
    inactive_opacity = 0.85,
  },
})
