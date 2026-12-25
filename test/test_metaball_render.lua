-- test_metaball_render: unit tests for banded/budgeted rendering, curves, and continuity

run_test("init_metaball populates display buffer and restores draw page", function()
 init_physics()
 cls(cfg.bg_col)
 init_metaball()
 assert_eq(peek(0x5f55), 0x60, "draw page must be restored to screen")
 assert_eq(mb_row_y, 0)

 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)
 assert_eq(pget(64, 126), cfg.wax_core_col, "bottom pool rendered on frame 0")
 local c1 = clusters[1]
 assert_eq(pget(flr(c1.x), flr(c1.y)), cfg.wax_core_col, "cluster 1 rendered on frame 0")
end)

run_test("budgeted blit prevents debug overlay ghosting when toggled off", function()
 init_physics()
 init_metaball()

 debug_enabled = true
 draw_metaballs_budgeted(nil, function() return 0 end)
 draw_debug()
 assert_eq(pget(2, cfg.cool_zone_y), cfg.zone_col, "zone line drawn while debug enabled")

 debug_enabled = false
 draw_metaballs_budgeted(nil, function() return 0 end)
 draw_debug()
 assert_eq(pget(2, cfg.cool_zone_y), cfg.bg_col, "zone line vanishes cleanly without ghosting")
end)

run_test("banded renderer with mb_pool_cache matches exact eval_field", function()
 clusters = {make_cluster(64, 98, 12, 0.8)}
 init_metaball()
 cls(cfg.bg_col)
 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)

 local all_balls = build_metaballs(clusters, cfg.base_pool)
 assert_eq(_count_mismatches_tol(32, 96, 95, 127, all_balls, 0.55), 0, "pool cache region within bilinear tolerance")
 assert_true(_count_mismatches(32, 96, 95, 127, all_balls) <= 60, "pool cache region has low bilinear mismatch count")
end)

run_test("merging clusters render continuous bridge and smooth 1px curves", function()
 local balls = {make_field_ball(50, 56, 12), make_field_ball(76, 56, 12)}
 cls(cfg.bg_col)
 render_balls(balls)

 for px = 50, 76 do
  assert_true(pget(px, 56) != cfg.bg_col, "bridge continuous at x=" .. px)
 end

 assert_eq(_count_mismatches_tol(40, 44, 87, 67, balls, 0.12), 0, "48x24 merge region within bilinear tolerance")
 assert_true(_count_mismatches(40, 44, 87, 67, balls) <= 30, "48x24 merge region has low bilinear mismatch count")

 local prev_x = nil
 local distinct_x = {}
 local distinct_count = 0
 for py = 45, 52 do
  local left_x = nil
  for px = 34, 52 do
   if pget(px, py) != cfg.bg_col then
    left_x = px
    break
   end
  end
  assert_true(left_x != nil, "upper-left contour exists at y=" .. py)
  if prev_x != nil then
   assert_true(abs(left_x - prev_x) <= 2, "smooth 1px step at y=" .. py)
  end
  prev_x = left_x
  if not distinct_x[left_x] then
   distinct_x[left_x] = true
   distinct_count += 1
  end
 end
 assert_true(distinct_count >= 3, "contour uses fine 1px steps rather than 4px blocks")
end)

run_test("separated clusters split cleanly with background between them", function()
 local balls = {make_field_ball(34, 56, 12), make_field_ball(94, 56, 12)}
 cls(cfg.bg_col)
 render_balls(balls)

 assert_eq(pget(64, 56), cfg.bg_col, "midpoint cleanly separated")
 assert_eq(pget(34, 56), cfg.wax_core_col, "left blob core solid")
 assert_eq(pget(94, 56), cfg.wax_core_col, "right blob core solid")
end)

run_test("full budgeted pass with debug overlay off renders cleanly without text", function()
 init_physics()
 debug_enabled = false
 init_metaball()

 draw_metaballs_budgeted(nil, function() return 0 end)
 draw_debug()

 assert_eq(pget(2, cfg.cool_zone_y), cfg.bg_col, "no cool zone line drawn")
 assert_eq(pget(2, 2), cfg.bg_col, "no debug hud text drawn")
 assert_eq(pget(64, 126), cfg.wax_core_col, "bottom pool renders cleanly")
 local c1 = clusters[1]
 assert_eq(pget(flr(c1.x), flr(c1.y)), cfg.wax_core_col, "cluster renders cleanly")
end)

run_test("no discontinuity across y=95..96 border between middle and lower sections", function()
 clusters = {make_cluster(64, 82, 12, 0.5)}
 init_metaball()
 cls(cfg.bg_col)
 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)

 local p95 = mb_pool_cache[95] and mb_pool_cache[95][64] or 0
 local p96 = mb_pool_cache[96] and mb_pool_cache[96][64] or 0
 assert_eq(p95, 0, "pool cache zero at y=95")
 assert_eq(p96, 0, "pool cache smoothly zero at y=96")

 local all_balls = build_metaballs(clusters, cfg.base_pool)
 assert_eq(_count_mismatches_tol(40, 68, 88, 127, all_balls, 0.55), 0, "y=68..127 region within bilinear tolerance")
 assert_true(_count_mismatches(40, 68, 88, 127, all_balls) <= 75, "y=68..127 region has low bilinear mismatch count")

 local transitions = 0
 local prev_wax = pget(64, 82) != cfg.bg_col
 for py = 83, 102 do
  local cur_wax = pget(64, py) != cfg.bg_col
  if cur_wax != prev_wax then
   transitions += 1
   prev_wax = cur_wax
  end
 end
 assert_true(transitions <= 1, "no detached green island below y=96 on centerline")
end)

run_test("adjusting t_rim via debug row invalidates pool cache and rebakes cleanly", function()
 local saved_rim = cfg.t_rim
 local saved_row = debug_row
 init_physics()
 init_metaball()
 assert_true(mb_pool_baked, "pool starts baked")

 mb_row_y = 24
 mb_col_x = 16
 debug_row = 3
 adjust_debug_row("lr", 1)
 assert_near(cfg.t_rim, saved_rim + cfg.thresh_step, 0.0001, "row 3 lr adjusts t_rim")
 assert_eq(mb_pool_baked, false, "t_rim change invalidates baked pool")
 assert_eq(mb_row_y, 0, "pass cursor resets to top row")
 assert_eq(mb_col_x, 0, "pass cursor resets to left column")

 step_metaball_pass(nil, function() return 0 end)
 assert_true(mb_pool_baked, "step_metaball_pass rebakes pool buffer")

 cfg.t_rim = saved_rim
 debug_row = saved_row
 init_metaball()
end)

run_test("adjusting bbox_mult and cull_mult via debug row 5 invalidates pool cache and rebakes", function()
 local saved_bbox = cfg.bbox_mult
 local saved_cull = cfg.cull_mult
 local saved_row = debug_row
 init_physics()
 init_metaball()
 assert_true(mb_pool_baked, "pool starts baked")

 debug_row = 5
 mb_row_y = 24
 mb_col_x = 16
 adjust_debug_row("lr", 1)
 assert_near(cfg.bbox_mult, saved_bbox + cfg.mult_step, 0.0001, "row 5 lr adjusts bbox_mult")
 assert_eq(mb_pool_baked, false, "bbox_mult change invalidates baked pool")
 assert_eq(mb_row_y, 0, "pass cursor resets after bbox_mult change")
 assert_eq(mb_col_x, 0, "col cursor resets after bbox_mult change")
 step_metaball_pass(nil, function() return 0 end)
 assert_true(mb_pool_baked, "pool rebakes after bbox_mult change")

 mb_row_y = 24
 mb_col_x = 16
 adjust_debug_row("ud", 1)
 assert_near(cfg.cull_mult, saved_cull + cfg.mult_step, 0.0001, "row 5 ud adjusts cull_mult")
 assert_eq(mb_pool_baked, false, "cull_mult change invalidates baked pool")
 assert_eq(mb_row_y, 0, "pass cursor resets after cull_mult change")
 assert_eq(mb_col_x, 0, "col cursor resets after cull_mult change")
 step_metaball_pass(nil, function() return 0 end)
 assert_true(mb_pool_baked, "pool rebakes after cull_mult change")

 cfg.bbox_mult = saved_bbox
 cfg.cull_mult = saved_cull
 debug_row = saved_row
 init_metaball()
end)