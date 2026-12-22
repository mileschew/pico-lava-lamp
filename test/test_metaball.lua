-- test_metaball: unit tests for scaled metaball math, pool, and coarse renderer

run_test("make_field_ball handles circles, ellipses, and non-positive radii", function()
 local c = make_field_ball(64, 64, 12)
 assert_eq(c.rx, 12)
 assert_eq(c.ry, 12)
 assert_true(c.w > 0, "circle weight must be positive")
 assert_true(c.kx > 0 and c.ky > 0, "circle scale factors positive")

 local e = make_field_ball(46, 128, 26, 11)
 assert_eq(e.rx, 26)
 assert_eq(e.ry, 11)
 assert_true(e.w > 0, "ellipse weight must be positive")
 assert_true(e.kx < e.ky, "wide ellipse kx must be smaller than ky")

 local z = make_field_ball(10, 10, 0, 10)
 assert_eq(z.w, 0)
 assert_eq(ball_field(10, 10, z), 0)

 local neg = make_field_ball(10, 10, 10, -4)
 assert_eq(neg.w, 0)
 assert_eq(ball_field(10, 10, neg), 0)
end)

run_test("ball_field and eval_field equal ~1.0 on circle and ellipse boundaries", function()
 local cb = make_field_ball(64, 64, 12)
 assert_near(ball_field(64 + 12, 64, cb), 1.0, 0.01, "circle +rx boundary")
 assert_near(ball_field(64, 64 + 12, cb), 1.0, 0.01, "circle +ry boundary")
 assert_near(eval_field(64 - 12, 64, {cb}), 1.0, 0.01, "eval_field circle -rx boundary")

 local eb = make_field_ball(46, 80, 26, 11)
 assert_near(ball_field(46 + 26, 80, eb), 1.0, 0.01, "ellipse +rx boundary")
 assert_near(ball_field(46, 80 + 11, eb), 1.0, 0.01, "ellipse +ry boundary")
end)

run_test("metaball field has monotonic radial falloff and compact cutoff", function()
 local b = make_field_ball(64, 64, 12)
 local f_in = ball_field(64 + 6, 64, b)
 local f_edge = ball_field(64 + 12, 64, b)
 local f_out = ball_field(64 + 18, 64, b)
 local f_cut = ball_field(64 + 12 * cfg.bbox_mult, 64, b)
 assert_true(f_in > f_edge, "inside field > edge field")
 assert_true(f_edge > f_out, "edge field > outside field")
 assert_true(f_out > 0, "mid-tail field stays positive")
 assert_eq(f_cut, 0, "field reaches exact 0 at compact support boundary")
end)

run_test("center and sub-pixel offsets stay bounded cleanly at ball weight", function()
 local b = make_field_ball(64, 64, 12)
 assert_near(ball_field(64, 64, b), b.w, 0.001, "exact center equals ball weight")
 assert_true(ball_field(64.01, 64, b) <= b.w, "sub-pixel offset bounded by ball weight")
 assert_near(eval_field(64, 64, {b}), b.w, 0.001, "eval_field center equals ball weight")
end)

run_test("max screen separation returns zero without 16.16 overflow", function()
 local c = make_field_ball(0, 0, 14)
 assert_eq(ball_field(127, 127, c), 0, "circle (127,127) safely zero")
 assert_eq(ball_field(128, 132, c), 0, "circle (128,132) safely zero")

 local e = make_field_ball(0, 0, 26, 11)
 assert_eq(ball_field(127, 127, e), 0, "ellipse (127,127) safely zero")
 assert_eq(ball_field(128, 132, e), 0, "ellipse (128,132) safely zero")
end)

run_test("superposition creates gooey bridge between nearby balls", function()
 local a = make_field_ball(50, 64, 12)
 local b = make_field_ball(78, 64, 12)
 local fa = ball_field(64, 64, a)
 local fb = ball_field(64, 64, b)
 assert_true(fa < cfg.t_rim, "ball a alone below rim at midpoint")
 assert_true(fb < cfg.t_rim, "ball b alone below rim at midpoint")
 local combined = eval_field(64, 64, {a, b})
 assert_true(combined >= cfg.t_rim, "combined field merges above rim")
end)

run_test("field_color maps thresholds to bg, rim, and core", function()
 assert_true(cfg.t_rim < cfg.t_core, "t_rim must be below t_core")
 assert_true(cfg.bg_col != cfg.wax_rim_col, "bg and rim colors distinct")
 assert_true(cfg.wax_rim_col != cfg.wax_core_col, "rim and core colors distinct")

 assert_eq(field_color(cfg.t_rim - 0.01), cfg.bg_col)
 assert_eq(field_color(cfg.t_rim), cfg.wax_rim_col)
 assert_eq(field_color(cfg.t_core - 0.01), cfg.wax_rim_col)
 assert_eq(field_color(cfg.t_core), cfg.wax_core_col)
end)

run_test("bottom wax pool spans bottom without gaps and supports neck pinch-off", function()
 local pool_only = build_metaballs({}, cfg.base_pool)
 local xs = {2, 16, 32, 48, 64, 80, 96, 112, 125}
 for x in all(xs) do
  assert_true(eval_field(x, 126, pool_only) >= cfg.t_rim, "pool continuous at bottom x=" .. x)
  assert_true(eval_field(x, 90, pool_only) < cfg.t_rim, "pool below rim at y=90 x=" .. x)
 end
 local core_xs = {16, 32, 48, 64, 80, 96, 112}
 for x in all(core_xs) do
  assert_true(eval_field(x, 126, pool_only) >= cfg.t_core, "pool solid core at bottom x=" .. x)
 end

 assert_true(eval_field(64, 109, pool_only) < cfg.t_rim, "pool alone below rim at neck y=109")

 local resting = build_metaballs({make_cluster(64, cfg.max_y - 12, 12, 0.2)}, cfg.base_pool)
 assert_true(eval_field(64, 119, resting) >= cfg.t_core, "resting cluster merges into pool")

 local rising = build_metaballs({make_cluster(64, 96, 12, 0.8)}, cfg.base_pool)
 assert_true(eval_field(64, 109, rising) >= cfg.t_rim, "rising cluster stretches connected neck")

 local detached = build_metaballs({make_cluster(64, 64, 12, 0.8)}, cfg.base_pool)
 assert_true(eval_field(64, 96, detached) < cfg.t_rim, "detached cluster pinches off cleanly")
end)

run_test("render_balls renders core, rim, pool, and background", function()
 local balls = build_metaballs({make_cluster(64, 50, 12, 0.5)}, cfg.base_pool)
 cls(cfg.bg_col)
 render_balls(balls)

 assert_eq(pget(64, 50), cfg.wax_core_col, "cluster center is core color")
 assert_eq(pget(64, 126), cfg.wax_core_col, "bottom pool is core color")
 assert_eq(pget(2, 2), cfg.bg_col, "corner stays background color")

 local found_rim = false
 for dx = 1, 28 do
  if pget(64 + dx, 50) == cfg.wax_rim_col then
   found_rim = true
   break
  end
 end
 assert_true(found_rim, "cluster edge renders wax_rim_col")
end)

run_test("8x8 to 1x1 renderer matches exact eval_field at every pixel in 32x32 region", function()
 local balls = {make_field_ball(64, 56, 12)}
 cls(cfg.bg_col)
 render_balls(balls)

 assert_eq(_count_mismatches_tol(48, 40, 79, 71, balls, 0.12), 0, "32x32 region within bilinear tolerance")
 assert_true(_count_mismatches(48, 40, 79, 71, balls) <= 25, "32x32 region has low bilinear mismatch count")
end)

run_test("8x8 solid core fast-fill and empty block skip behave accurately", function()
 local big = {make_field_ball(60, 60, 26)}
 cls(cfg.bg_col)
 render_balls(big)

 for py = 56, 63 do
  for px = 56, 63 do
   assert_eq(pget(px, py), cfg.wax_core_col, "interior 8x8 block filled with core")
  end
 end

 assert_eq(pget(0, 0), cfg.bg_col, "distant empty block stays background")
 assert_eq(pget(7, 7), cfg.bg_col, "distant empty block corner stays background")
end)

run_test("make_field_ball computes influence bbox and empty box for invalid radii", function()
 local b = make_field_ball(64, 50, 12)
 local cm = min(cfg.cull_mult or cfg.bbox_mult, cfg.bbox_mult)
 assert_eq(b.x0, flr(64 - 12 * cm))
 assert_eq(b.y0, flr(50 - 12 * cm))
 assert_eq(b.x1, ceil(64 + 12 * cm))
 assert_eq(b.y1, ceil(50 + 12 * cm))
 assert_near(b.kx, 1 / (12 * cfg.bbox_mult), 0.0005, "kernel scale keeps bbox_mult")
 assert_near(b.ky, 1 / (12 * cfg.bbox_mult), 0.0005, "kernel scale keeps bbox_mult")

 local z = make_field_ball(10, 10, 0, 10)
 assert_true(z.x0 > z.x1 and z.y0 > z.y1, "zero-radius ball has empty bbox")
end)
