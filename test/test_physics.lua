-- test_physics: unit tests for thermal physics and cluster schema

run_test("cfg defaults are sane", function()
 assert_eq(cfg.bg_col, 0, "bg_col should be black (0)")
 assert_eq(cfg.wax_col, 11, "wax_col should be light green (11)")
 assert_true(cfg.cool_zone_y < cfg.heat_zone_y, "cool zone must be above heat zone")
end)

run_test("make_cluster uses flat schema and preserves temp=0", function()
 local c = make_cluster(64, 64, 10, 0)
 assert_eq(c.x, 64)
 assert_eq(c.y, 64)
 assert_eq(c.vx, 0)
 assert_eq(c.vy, 0)
 assert_eq(c.r, 10)
 assert_eq(c.temp, 0)
 assert_true(c.pos == nil, "no nested pos table")
 assert_true(c.vel == nil, "no nested vel table")
end)

run_test("pico-8 map builtin is not shadowed", function()
 assert_eq(type(map), "function", "map builtin must remain a function")
end)

run_test("init_physics spawns 1 centered cluster", function()
 init_physics()
 assert_eq(#clusters, 1)
 assert_eq(clusters[1].x, 64)
 assert_eq(clusters[1].y, 64)
 assert_eq(clusters[1].r, cfg.default_r)
 assert_eq(clusters[1].temp, cfg.default_temp)
end)

run_test("heating zone increases temp and clamps at 1", function()
 local c = make_cluster(64, cfg.heat_zone_y + 1, 12, 0.5)
 update_cluster_temp(c)
 assert_near(c.temp, 0.5 + cfg.heat_rate)

 c.temp = 0.999
 update_cluster_temp(c)
 assert_eq(c.temp, 1)
end)

run_test("cooling zone decreases temp and clamps at 0", function()
 local c = make_cluster(64, cfg.cool_zone_y - 1, 12, 0.5)
 update_cluster_temp(c)
 assert_near(c.temp, 0.5 - cfg.cool_rate)

 c.temp = 0.001
 update_cluster_temp(c)
 assert_eq(c.temp, 0)
end)

run_test("neutral middle zone leaves temp unchanged", function()
 local c = make_cluster(64, 64, 12, 0.42)
 update_cluster_temp(c)
 assert_eq(c.temp, 0.42)
end)

run_test("buoyancy vs gravity and viscous drag", function()
 local cold = make_cluster(64, 64, 12, 0)
 update_cluster_motion(cold)
 assert_true(cold.vy > 0, "cold cluster should accelerate downward")

 local hot = make_cluster(64, 64, 12, 1)
 update_cluster_motion(hot)
 assert_true(hot.vy < 0, "hot cluster should accelerate upward")

 local neutral_temp = cfg.gravity / cfg.buoyancy_scale
 local neutral = make_cluster(64, 64, 12, neutral_temp)
 neutral.vy = 1
 update_cluster_motion(neutral)
 assert_near(neutral.vy, cfg.drag, 0.0005, "neutral buoyancy decays by drag")
end)

run_test("bounds clamping respects radius and damps floor/ceiling/walls", function()
 local r = 12
 local floor_c = make_cluster(64, cfg.max_y, r, 0)
 floor_c.vy = 2
 clamp_cluster_bounds(floor_c)
 assert_eq(floor_c.y, cfg.max_y - r)
 assert_eq(floor_c.vy, 0)

 local ceil_c = make_cluster(64, cfg.min_y, r, 1)
 ceil_c.vy = -2
 clamp_cluster_bounds(ceil_c)
 assert_eq(ceil_c.y, cfg.min_y + r)
 assert_eq(ceil_c.vy, 0)

 local left_c = make_cluster(cfg.min_x, 64, r, 0.5)
 left_c.vx = -1.5
 clamp_cluster_bounds(left_c)
 assert_eq(left_c.x, cfg.min_x + r)
 assert_eq(left_c.vx, 0)

 local right_c = make_cluster(cfg.max_x, 64, r, 0.5)
 right_c.vx = 1.5
 clamp_cluster_bounds(right_c)
 assert_eq(right_c.x, cfg.max_x - r)
 assert_eq(right_c.vx, 0)
end)

run_test("900-tick thermal cycle rises, cools, and stays in bounds", function()
 local c = make_cluster(64, 64, cfg.default_r, cfg.default_temp)
 local min_y_seen = c.y
 local max_y_seen = c.y
 local max_temp_seen = c.temp
 local min_temp_seen = c.temp

 for i = 1, 900 do
  update_cluster(c)
  if c.y < min_y_seen then min_y_seen = c.y end
  if c.y > max_y_seen then max_y_seen = c.y end
  if c.temp > max_temp_seen then max_temp_seen = c.temp end
  if c.temp < min_temp_seen then min_temp_seen = c.temp end
  assert_true(c.y >= cfg.min_y + c.r and c.y <= cfg.max_y - c.r, "y out of bounds")
  assert_true(c.x >= cfg.min_x + c.r and c.x <= cfg.max_x - c.r, "x out of bounds")
 end

 assert_true(max_y_seen >= cfg.heat_zone_y, "must reach bottom heating zone")
 assert_true(max_temp_seen > 0.7, "must heat above 0.7")
 assert_true(min_y_seen <= cfg.cool_zone_y, "must reach top cooling zone")
 assert_true(min_temp_seen < 0.3, "must cool below 0.3")
end)
