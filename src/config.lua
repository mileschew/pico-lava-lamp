-- config: constants and tuning parameters
cfg = {
 -- screen
 screen_w = 128,
 screen_h = 128,

 -- early dev colors (phases 1-2.3)
 bg_col = 0,            -- black
 wax_col = 11,          -- light green
 zone_col = 5,          -- dark grey for debug zone lines
 text_col = 7,          -- white for debug text

 -- thermal zones (0 = top, 127 = bottom)
 cool_zone_y = 32,
 heat_zone_y = 96,

 -- thermal rates (temp in [0, 1] per 30fps tick)
 heat_rate = 0.0063,
 cool_rate = 0.0044,
 rate_step = 0.0005,
 rate_min = 0.0005,
 rate_max = 0.02,

 -- physics (30fps tick)
 gravity = 0.02,
 buoyancy_scale = 0.04, -- neutral buoyancy at temp = 0.5
 drag = 0.96,           -- heavy viscous fluid drag per tick
 wall_damping = 0,      -- absorb impact velocity (no snappy bounce)

 -- bounds (tunable so phase 2 base pool can allow deeper sinking)
 min_x = 0,
 max_x = 127,
 min_y = 0,
 max_y = 127,

 -- single-cluster sandbox defaults
 default_r = 12,
 default_temp = 0.25,   -- starts slightly cool so it sinks and starts cycling

 -- debug
 debug_default = true
}
