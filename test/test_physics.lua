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
