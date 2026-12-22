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

run_test("debug_cluster_hud reports y, vx, and vy without temp", function()
 local c = {y = 104.2, vx = -0.146, vy = 0.254, temp = 0.8}
 local s = debug_cluster_hud(c)
 assert_eq(s, "y:104 vx:-0.15 vy:0.25")
end)
