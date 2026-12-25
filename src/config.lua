-- config: constants and tuning parameters
cfg = {
 -- screen
 screen_w = 128,
 screen_h = 128,

 -- early dev colors (phases 1-2.3)
 bg_col = 0,            -- black
 wax_rim_col = 3,       -- dark green outer wax rim
 wax_core_col = 11,     -- light green brighter inner wax core
 bbox_col = 1,          -- dark blue for debug bounding boxes
 zone_col = 5,          -- dark grey for debug zone lines
 text_col = 7,          -- white for debug text
 text_sel_col = 15,     -- peach/color 15 for selected debug row
 sat_debug_col = 8,     -- red 1px satellite markers in debug view
 sat_cd_debug_col = 7, -- blue 1px satellite markers while in transfer cooldown

 -- thermal zones (0 = top, 127 = bottom)
 cool_zone_y = 32,
 mid_cool_zone_y = 80,
 heat_zone_y = 106,

 -- thermal rates (temp in [0, 1] per 30fps tick)
 heat_rate = 0.0063,
 cool_rate = 0.0054,
 mid_cool_rate = 0.0010,
 rate_step = 0.0005,
 rate_min = 0.0005,
 rate_max = 0.02,

 -- physics (30fps tick)
 gravity = 0.02,
 buoyancy_scale = 0.04, -- neutral buoyancy at temp = 0.5
 drag = 0.96,           -- heavy viscous fluid drag per tick
 wall_damping = 0,      -- absorb impact velocity (no snappy bounce)
 wander_speed = 0.002,  -- phase turns per 30fps tick (~16.7s period)
 wander_force = 0.003,  -- gentle horizontal acceleration per tick
 bottom_center_force = 0.02, -- inward horizontal pull when touching bottom
 top_edge_force = 0.012,      -- outward horizontal push when touching top
 repel_margin = 1.0,    -- multiplier on (r1 + r2) where soft repulsion begins
 repel_strength = 0.02, -- mild anchor-to-anchor push at full overlap
 repel_margin_midair = 1.5,   -- wider repulsion reach above heat_zone_y
 repel_strength_midair = 0.04,-- gentle midair deflection for passing roll-off
 repel_ramp_h = 24,           -- vertical ramp band above heat_zone_y (96 -> 72)
 dist_scale = 4,        -- divisor before squaring to prevent 16.16 overflow

 -- bounds (tunable so phase 2 base pool can allow deeper sinking)
 min_x = 0,
 max_x = 127,
 min_y = 0,
 max_y = 131,

 -- metaball rendering (phases 2-3)
 block_size = 8,        -- 8x8 coarse-to-fine block size
 cpu_budget = 0.6,     -- per-frame stat(1) budget for metaball block stepping
 backbuffer_addr = 0x0000,
 display_buf_addr = 0x8000,
 pool_buf_addr = 0xa000,
 screen_addr = 0x6000,
 screen_bytes = 0x2000,
 t_skip = 0.43,         -- conservative 8x8 4-corner skip threshold
 t_skip_4 = 0.67,       -- conservative 4x4 4-corner skip threshold
 t_rim = 0.9,           -- outer wax boundary threshold
 t_core = 2.0,         -- inner wax core threshold
 t_solid_4 = 2.12,      -- conservative 4x4 4-corner solid-core threshold
 t_solid_core = 2.25,   -- conservative 8x8 4-corner solid-core threshold
 thresh_step = 0.02,    -- live debug adjustment step for field thresholds
 thresh_min = 0,        -- lower clamp bound for field thresholds
 thresh_max = 5,        -- upper clamp bound for field thresholds
 bbox_mult = 2.0,       -- influence reach multiplier on rx/ry for compact support
 cull_mult = 1.6,       -- tighter culling window multiplier on rx/ry (<= bbox_mult)
 mult_step = 0.05,      -- live debug step for bbox_mult / cull_mult
 mult_min = 1.1,        -- keep strictly > 1.0 to avoid field_weight() singularity
 mult_max = 4,          -- upper clamp bound for reach multipliers
 stick_merge_in = 1.12,  -- (r1 + r2) multiplier where touching clusters begin fusing
 stick_merge_out = 1.55, -- (r1 + r2) multiplier where separated clusters reset to max
 stick_merge_step = 0.02, -- live debug step for stick merge distances
 stick_merge_min = 0,     -- lower clamp bound for stick merge distances
 stick_merge_max = 3,     -- upper clamp bound for stick merge distances
 stick_ramp_rate = 0.12, -- per-tick ramp from 0 -> 1 while fusing (~8 ticks)
 stick_unmerge_rate = 0.08, -- per-tick ramp from 1 -> 0 when separating past stick_merge_out
 stick_rate_step = 0.01,    -- live debug step for stick ramp/unmerge rates
 stick_rate_min = 0.01,     -- floor prevents permanently locked clusters
 stick_rate_max = 1,        -- upper clamp bound for per-tick stick rates
 base_pool = {
  {x = 14, y = 129, rx = 24, ry = 10},
  {x = 46, y = 128, rx = 26, ry = 11},
  {x = 60, y = 125, rx = 26, ry = 11},
  {x = 68, y = 125, rx = 26, ry = 11},
  {x = 81, y = 128, rx = 26, ry = 11},
  {x = 113, y = 129, rx = 24, ry = 10}
 },

 -- cluster defaults & multi-ball seeds
 default_r = 12,
 default_temp = 0.25,   -- starts slightly cool so it sinks and starts cycling
 cluster_seeds = {
  {x = 34, y = 104, r = 20,  temp = 0.80, phase = 0.00, sat_count = 4},
  {x = 64, y = 62,  r = 15,  temp = 0.25, phase = 0.27, sat_count = 3},
  {x = 94, y = 36,  r = 12,  temp = 0.15, phase = 0.54, sat_count = 2},
  {x = 52, y = 92,  r = 10,   temp = 0.65, phase = 0.81, sat_count = 3}
--   {x = 24, y = 44,  r = 8, temp = 0.70, phase = 0.15, sat_count = 3}
--   {x = 102, y = 84, r = 7, temp = 0.35, phase = 0.68, sat_count = 2}
 },

 -- satellite metaballs (phase 4)
 sat_count = 2,
 sat_r_min = 4.5,
 sat_r_scales = {0.52, 0.46, 0.42},
 sat_orbit_scales = {0.65, 0.78, 0.56},
 sat_orbit_speeds = {0.0018, -0.0023, 0.0014},
 sat_stiffness = {0.014, 0.010, 0.017},
 sat_drag = 0.82,
 sat_squish_zone = 16,
 sat_squish_x = 0.55,
 sat_squish_y = 0.65,
 sat_squish_min_x = 0.45,
 sat_min_count = 1,          -- minimum satellites retained by a donor cluster
 sat_max_count = 5,          -- maximum satellites allowed on a receiver cluster
 sat_transfer_margin = 0.85, -- dist_dst < dist_src * margin required to transfer
 sat_transfer_cd = 60,       -- cooldown ticks after transfer (~2s at 30fps)
 sat_orbit_lerp = 0.08,      -- per-tick lerp rate of orbit_r toward target_orbit_r

 -- debug
 debug_default = false,
 cpu_window_ticks = 90  -- 3-second min/max CPU window at 30fps
}
