-- test_debug: unit tests for debug overlay and tuning controls

run_test("toggle_debug flips debug_enabled", function()
 init_debug()
 local initial = debug_enabled
 toggle_debug()
 assert_eq(debug_enabled, not initial)
 toggle_debug()
 assert_eq(debug_enabled, initial)
end)

run_test("adjust_heat_rate steps and clamps within bounds", function()
 local saved = cfg.heat_rate
 cfg.heat_rate = 0.004
 adjust_heat_rate(cfg.rate_step)
 assert_near(cfg.heat_rate, 0.004 + cfg.rate_step, 0.0001)

 adjust_heat_rate(-1)
 assert_eq(cfg.heat_rate, cfg.rate_min)

 adjust_heat_rate(1)
 assert_eq(cfg.heat_rate, cfg.rate_max)

 cfg.heat_rate = saved
end)

run_test("adjust_cool_rate steps and clamps within bounds", function()
 local saved = cfg.cool_rate
 cfg.cool_rate = 0.004
 adjust_cool_rate(-cfg.rate_step)
 assert_near(cfg.cool_rate, 0.004 - cfg.rate_step, 0.0001)

 adjust_cool_rate(-1)
 assert_eq(cfg.cool_rate, cfg.rate_min)

 adjust_cool_rate(1)
 assert_eq(cfg.cool_rate, cfg.rate_max)

 cfg.cool_rate = saved
end)

run_test("fmt_dec rounds cleanly for 2 and 4 decimal scales", function()
 assert_near(fmt_dec(0.126, 100), 0.13, 0.0001)
 assert_near(fmt_dec(-0.154, 100), -0.15, 0.0001)
 assert_near(fmt_dec(0.0045, 10000), 0.0045, 0.0001)
end)

run_test("draw_debug renders all thermal zone lines when enabled", function()
 local saved_clusters = clusters
 local saved_debug = debug_enabled
 clusters = {}
 debug_enabled = true
 cls(cfg.bg_col)
 draw_debug()
 assert_eq(pget(2, cfg.cool_zone_y), cfg.zone_col, "top cool zone line drawn")
 assert_eq(pget(2, cfg.mid_cool_zone_y), cfg.zone_col, "mid cool zone line drawn")
 assert_eq(pget(2, cfg.heat_zone_y), cfg.zone_col, "heat zone line drawn")
 clusters = saved_clusters
 debug_enabled = saved_debug
end)

run_test("record_cpu_sample tracks min/max and resets after window", function()
 reset_cpu_stats()
 record_cpu_sample(50)
 record_cpu_sample(22)
 record_cpu_sample(74)
 record_cpu_sample(40)
 assert_eq(debug_cpu_hud(), "cpu min:22% avg:47% max:74%")

 for i = 5, cfg.cpu_window_ticks do
  record_cpu_sample(40)
 end
 assert_eq(debug_cpu_hud(), "cpu min:22% avg:40% max:74%", "window holds through final tick")

 record_cpu_sample(35)
 assert_eq(debug_cpu_hud(), "cpu min:35% avg:35% max:35%", "window resets on next tick")
 assert_eq(cpu_ticks, 1)

 local saved_debug = debug_enabled
 debug_enabled = true
 toggle_debug()
 toggle_debug()
 assert_eq(cpu_min, nil, "re-enabling debug clears cpu_min")
 assert_eq(cpu_max, nil, "re-enabling debug clears cpu_max")
 assert_eq(cpu_sum, 0, "re-enabling debug clears cpu_sum")
 assert_eq(cpu_ticks, 0, "re-enabling debug clears cpu_ticks")
 debug_enabled = saved_debug
end)

run_test("draw_debug colors satellites in transfer cooldown blue", function()
 local saved_clusters = clusters
 local saved_debug = debug_enabled
 local c = make_cluster(64, 64, 12, 0.5, 0, 2)
 c.sats[1].x, c.sats[1].y, c.sats[1].transfer_cd = 50, 50, 0
 c.sats[2].x, c.sats[2].y, c.sats[2].transfer_cd = 70, 50, 10
 clusters = {c}
 debug_enabled = true
 cls(cfg.bg_col)
 draw_debug()
 assert_eq(pget(50, 50), cfg.sat_debug_col, "idle satellite uses default debug color")
 assert_eq(pget(70, 50), cfg.sat_cd_debug_col, "cooldown satellite uses blue debug color")
 clusters = saved_clusters
 debug_enabled = saved_debug
end)

run_test("cycle_debug_row wraps through all rows and init_debug resets", function()
 init_debug()
 assert_eq(#debug_rows, 7, "seven debug rows configured")
 assert_eq(debug_row, 1, "init_debug starts on row 1")
 for expected = 2, 7 do
  cycle_debug_row()
  assert_eq(debug_row, expected)
 end
 cycle_debug_row()
 assert_eq(debug_row, 1, "wraps back to row 1")

 debug_row = 5
 toggle_debug()
 toggle_debug()
 assert_eq(debug_row, 5, "toggle_debug preserves selected row")

 init_debug()
 assert_eq(debug_row, 1, "init_debug resets row to 1")
end)

run_test("adjust_debug_row updates and clamps each row's cfg keys", function()
 local saved = {
  heat_rate = cfg.heat_rate,
  cool_rate = cfg.cool_rate,
  t_skip = cfg.t_skip,
  t_skip_4 = cfg.t_skip_4,
  t_rim = cfg.t_rim,
  t_core = cfg.t_core,
  t_solid_4 = cfg.t_solid_4,
  t_solid_core = cfg.t_solid_core,
  bbox_mult = cfg.bbox_mult,
  cull_mult = cfg.cull_mult,
  stick_merge_in = cfg.stick_merge_in,
  stick_merge_out = cfg.stick_merge_out,
  stick_ramp_rate = cfg.stick_ramp_rate,
  stick_unmerge_rate = cfg.stick_unmerge_rate
 }
 local saved_row = debug_row

 local checks = {
  {row = 1, lr = "heat_rate", ud = "cool_rate", step = cfg.rate_step, lo = cfg.rate_min, hi = cfg.rate_max},
  {row = 2, lr = "t_skip", ud = "t_skip_4", step = cfg.thresh_step, lo = cfg.thresh_min, hi = cfg.thresh_max},
  {row = 3, lr = "t_rim", ud = "t_core", step = cfg.thresh_step, lo = cfg.thresh_min, hi = cfg.thresh_max},
  {row = 4, lr = "t_solid_4", ud = "t_solid_core", step = cfg.thresh_step, lo = cfg.thresh_min, hi = cfg.thresh_max},
  {row = 5, lr = "bbox_mult", ud = "cull_mult", step = cfg.mult_step, lo = cfg.mult_min, hi = cfg.mult_max},
  {row = 6, lr = "stick_merge_in", ud = "stick_merge_out", step = cfg.stick_merge_step, lo = cfg.stick_merge_min, hi = cfg.stick_merge_max},
  {row = 7, lr = "stick_ramp_rate", ud = "stick_unmerge_rate", step = cfg.stick_rate_step, lo = cfg.stick_rate_min, hi = cfg.stick_rate_max}
 }

 for c in all(checks) do
  debug_row = c.row
  local v_lr = cfg[c.lr]
  adjust_debug_row("lr", 1)
  assert_near(cfg[c.lr], mid(c.lo, v_lr + c.step, c.hi), 0.0001, c.lr .. " step +")
  adjust_debug_row("lr", -1000)
  assert_eq(cfg[c.lr], c.lo, c.lr .. " clamps min")
  adjust_debug_row("lr", 1000)
  assert_eq(cfg[c.lr], c.hi, c.lr .. " clamps max")

  local v_ud = cfg[c.ud]
  adjust_debug_row("ud", -1)
  assert_near(cfg[c.ud], mid(c.lo, v_ud - c.step, c.hi), 0.0001, c.ud .. " step -")
  adjust_debug_row("ud", -1000)
  assert_eq(cfg[c.ud], c.lo, c.ud .. " clamps min")
  adjust_debug_row("ud", 1000)
  assert_eq(cfg[c.ud], c.hi, c.ud .. " clamps max")
 end

 for k, v in pairs(saved) do cfg[k] = v end
 debug_row = saved_row
end)

run_test("update_debug cycles rows on X and gates inputs on debug_enabled", function()
 local saved_btnp = btnp
 local saved_debug = debug_enabled
 local saved_row = debug_row
 local saved_hr = cfg.heat_rate
 local saved_skip = cfg.t_skip
 local saved_skip4 = cfg.t_skip_4
 local pressed = {}
 btnp = function(b) return pressed[b] == true end

 debug_enabled = true
 debug_row = 1
 cfg.heat_rate = 0.005
 cfg.t_skip = 0.43
 cfg.t_skip_4 = 0.67

 pressed = {[5] = true}
 update_debug()
 assert_eq(debug_row, 2, "X cycles from row 1 to row 2")

 pressed = {[1] = true, [2] = true}
 update_debug()
 assert_near(cfg.t_skip, 0.43 + cfg.thresh_step, 0.0001, "right increases t_skip on row 2")
 assert_near(cfg.t_skip_4, 0.67 + cfg.thresh_step, 0.0001, "up increases t_skip_4 on row 2")
 assert_near(cfg.heat_rate, 0.005, 0.0001, "row 1 heat_rate unchanged")

 debug_enabled = false
 pressed = {[5] = true, [0] = true, [3] = true}
 update_debug()
 assert_eq(debug_row, 2, "X ignored when debug disabled")
 assert_near(cfg.t_skip, 0.43 + cfg.thresh_step, 0.0001, "left ignored when debug disabled")
 assert_near(cfg.t_skip_4, 0.67 + cfg.thresh_step, 0.0001, "down ignored when debug disabled")

 btnp = saved_btnp
 debug_enabled = saved_debug
 debug_row = saved_row
 cfg.heat_rate = saved_hr
 cfg.t_skip = saved_skip
 cfg.t_skip_4 = saved_skip4
end)

run_test("draw_debug highlights selected row in color 15 and others in white", function()
 local saved_clusters = clusters
 local saved_debug = debug_enabled
 local saved_row = debug_row
 clusters = {}
 debug_enabled = true

 local function check_band_color(y0, expected_col, label)
  local found = 0
  for y = y0, y0 + 4 do
   for x = 2, 40 do
    local col = pget(x, y)
    if col != cfg.bg_col then
     found += 1
     assert_eq(col, expected_col, label .. " pixel color at " .. x .. "," .. y)
    end
   end
  end
  assert_true(found > 0, label .. " drew visible pixels")
 end

 for sel = 1, #debug_rows do
  debug_row = sel
  cls(cfg.bg_col)
  draw_debug()
  check_band_color(2, cfg.text_col, "cpu hud sel=" .. sel)
  for i = 1, #debug_rows do
   local want = i == sel and cfg.text_sel_col or cfg.text_col
   check_band_color(9 + (i - 1) * 6, want, "row " .. i .. " sel=" .. sel)
  end
  assert_eq(pget(2, cfg.cool_zone_y), cfg.zone_col, "cool zone line intact sel=" .. sel)
 end

 clusters = saved_clusters
 debug_enabled = saved_debug
 debug_row = saved_row
end)
