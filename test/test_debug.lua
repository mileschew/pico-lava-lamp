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
