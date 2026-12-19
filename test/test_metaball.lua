-- test_metaball: unit tests for scaled metaball math, pool, and coarse renderer

local function _count_mismatches(x0, y0, x1, y1, balls)
 local m = 0
 for py = y0, y1 do
  for px = x0, x1 do
   if pget(px, py) != field_color(eval_field(px, py, balls)) then m += 1 end
  end
 end
 return m
end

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
  assert_true(eval_field(x, 126, pool_only) >= cfg.t_core, "pool solid at bottom x=" .. x)
  assert_true(eval_field(x, 90, pool_only) < cfg.t_rim, "pool below rim at y=90 x=" .. x)
 end

 assert_true(eval_field(64, 113, pool_only) < cfg.t_rim, "pool alone below rim at neck y=113")

 local resting = build_metaballs({make_cluster(64, cfg.max_y - 12, 12, 0.2)}, cfg.base_pool)
 assert_true(eval_field(64, 119, resting) >= cfg.t_core, "resting cluster merges into pool")

 local rising = build_metaballs({make_cluster(64, 100, 12, 0.8)}, cfg.base_pool)
 assert_true(eval_field(64, 113, rising) >= cfg.t_rim, "rising cluster stretches connected neck")

 local detached = build_metaballs({make_cluster(64, 64, 12, 0.8)}, cfg.base_pool)
 assert_true(eval_field(64, 96, detached) < cfg.t_rim, "detached cluster pinches off cleanly")
end)

run_test("build_metaballs combines clusters, satellites, and base_pool", function()
 init_physics()
 local total_sats = 0
 for c in all(clusters) do
  total_sats += #c.sats
 end
 assert_true(total_sats >= #clusters * 2, "at least 2 satellites per cluster")
 local balls = build_metaballs()
 assert_eq(#balls, #clusters + total_sats + #cfg.base_pool)
end)

run_test("draw_metaballs renders core, rim, pool, and background", function()
 local balls = build_metaballs({make_cluster(64, 50, 12, 0.5)}, cfg.base_pool)
 cls(cfg.bg_col)
 draw_metaballs(balls)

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
 draw_metaballs(balls)

 assert_eq(_count_mismatches(48, 40, 79, 71, balls), 0, "all 1024 pixels in 32x32 region match exact 1px field")
end)

run_test("8x8 solid core fast-fill and empty block skip behave accurately", function()
 local big = {make_field_ball(64, 64, 20)}
 cls(cfg.bg_col)
 draw_metaballs(big)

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
 assert_eq(b.x0, flr(64 - 12 * cfg.bbox_mult))
 assert_eq(b.y0, flr(50 - 12 * cfg.bbox_mult))
 assert_eq(b.x1, ceil(64 + 12 * cfg.bbox_mult))
 assert_eq(b.y1, ceil(50 + 12 * cfg.bbox_mult))

 local z = make_field_ball(10, 10, 0, 10)
 assert_true(z.x0 > z.x1 and z.y0 > z.y1, "zero-radius ball has empty bbox")
end)

run_test("bbox_overlaps handles overlapping, touching, disjoint, and empty boxes", function()
 local b = make_field_ball(50, 50, 10)
 assert_true(bbox_overlaps(b, 45, 45, 55, 55), "interior overlap")
 assert_true(bbox_overlaps(b, b.x1, b.y1, b.x1 + 8, b.y1 + 8), "touching corner overlaps")
 assert_true(not bbox_overlaps(b, b.x1 + 1, 0, b.x1 + 8, 127), "disjoint to the right")
 assert_true(not bbox_overlaps(b, 0, b.y1 + 1, 127, b.y1 + 8), "disjoint below")

 local z = make_field_ball(50, 50, 0)
 assert_true(not bbox_overlaps(z, 0, 0, 127, 127), "empty bbox never overlaps")
end)

run_test("collect_balls_in_rect keeps overlapping balls and skips distant ones", function()
 local near = make_field_ball(20, 20, 8)
 local far = make_field_ball(110, 110, 8)
 local zero = make_field_ball(20, 20, 0)
 local list = {near, far, zero}

 local hit = collect_balls_in_rect(list, 0, 0, 31, 31)
 assert_eq(#hit, 1)
 assert_eq(hit[1].x, 20)

 local empty = collect_balls_in_rect(list, 60, 60, 70, 70)
 assert_eq(#empty, 0)
end)

run_test("init_metaball populates display buffer and restores draw page", function()
 init_physics()
 cls(cfg.bg_col)
 init_metaball()
 assert_eq(peek(0x5f55), 0x60, "draw page must be restored to screen")
 assert_eq(mb_band, 0)

 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)
 assert_eq(pget(64, 126), cfg.wax_core_col, "bottom pool rendered on frame 0")
 local c1 = clusters[1]
 assert_eq(pget(flr(c1.x), flr(c1.y)), cfg.wax_core_col, "cluster 1 rendered on frame 0")
end)

run_test("draw_metaballs_banded cycles bands and publishes updated clusters", function()
 clusters = {make_cluster(32, 48, 12, 0.5)}
 init_metaball()
 cls(cfg.bg_col)

 clusters[1].x = 96
 clusters[1].y = 48
 for s in all(clusters[1].sats) do
  s.x = 96 + s.ox
  s.y = 48 + s.oy
 end
 update_cluster_bbox(clusters[1])

 local bands = cfg.render_bands
 for step = 1, bands do
  assert_eq(mb_band, (step - 1) % bands)
  draw_metaballs_banded()
  assert_eq(peek(0x5f55), 0x60, "draw page restored after band")
 end

 assert_eq(mb_band, 0, "band counter wraps back to 0")
 assert_eq(pget(96, 48), cfg.wax_core_col, "new cluster position published after full pass")
 assert_eq(pget(32, 48), cfg.bg_col, "old cluster position cleared")
end)

run_test("banded blit prevents debug overlay ghosting when toggled off", function()
 init_physics()
 init_metaball()

 debug_enabled = true
 draw_metaballs_banded()
 draw_debug()
 assert_eq(pget(2, cfg.cool_zone_y), cfg.zone_col, "zone line drawn while debug enabled")

 debug_enabled = false
 draw_metaballs_banded()
 draw_debug()
 assert_eq(pget(2, cfg.cool_zone_y), cfg.bg_col, "zone line vanishes cleanly without ghosting")
end)

run_test("banded renderer with mb_pool_cache matches exact eval_field", function()
 clusters = {make_cluster(64, 98, 12, 0.8)}
 init_metaball()
 cls(cfg.bg_col)
 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)

 local all_balls = build_metaballs(clusters, cfg.base_pool)
 assert_eq(_count_mismatches(32, 96, 95, 127, all_balls), 0, "pool cache matches exact eval_field pixel-for-pixel")
end)

run_test("merging clusters render continuous bridge and smooth 1px curves", function()
 local balls = {make_field_ball(50, 56, 12), make_field_ball(76, 56, 12)}
 cls(cfg.bg_col)
 draw_metaballs(balls)

 for px = 50, 76 do
  assert_true(pget(px, 56) != cfg.bg_col, "bridge continuous at x=" .. px)
 end

 assert_eq(_count_mismatches(40, 44, 87, 67, balls), 0, "48x24 merge region matches exact 1px field")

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
 draw_metaballs(balls)

 assert_eq(pget(64, 56), cfg.bg_col, "midpoint cleanly separated")
 assert_eq(pget(34, 56), cfg.wax_core_col, "left blob core solid")
 assert_eq(pget(94, 56), cfg.wax_core_col, "right blob core solid")
end)

run_test("full banded pass with debug overlay off renders cleanly without text", function()
 init_physics()
 debug_enabled = false
 init_metaball()

 for f = 1, cfg.render_bands do
  draw_metaballs_banded()
  draw_debug()
 end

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
 assert_eq(_count_mismatches(40, 68, 88, 127, all_balls), 0, "all pixels across y=68..127 match exact 1px field")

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

local function _render_rows(y0, y1, g)
 cls(cfg.bg_col)
 for r = y0, y1, cfg.block_size do
  render_metaball_row(r, min(r + cfg.block_size - 1, y1), g, nil)
 end
end

local function _count_grp_mismatches(x0, y0, x1, y1, g, pc)
 local m = 0
 for py = y0, y1 do
  for px = x0, x1 do
   if pget(px, py) != field_color(eval_groups_field(px, py, g, pc)) then m += 1 end
  end
 end
 return m
end

run_test("full 128x128 6-ball banded render has zero mismatches vs exact eval_groups_field", function()
 init_physics()
 init_metaball()
 cls(cfg.bg_col)
 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)
 assert_eq(_count_grp_mismatches(0, 0, 127, 127, mb_groups, mb_pool_cache), 0, "all 16384 pixels match exact eval_groups_field")
end)

run_test("build_cluster_groups and collect_groups_in_rect use combined bbox", function()
 local c = make_cluster(40, 50, 10, 0.5, 0, 2)
 c.sats[1].x = 68
 c.sats[1].y = 50
 update_cluster_bbox(c)

 local groups = build_cluster_groups({c})
 assert_eq(#groups, 1)
 local g = groups[1]
 assert_eq(g.x0, c.bbox.x0)
 assert_eq(g.y0, c.bbox.y0)
 assert_eq(g.x1, c.bbox.x1)
 assert_eq(g.y1, c.bbox.y1)
 assert_eq(#g.balls, 3)

 local sat_only = collect_groups_in_rect(groups, 72, 48, 79, 55)
 assert_eq(#sat_only, 1, "rect overlapping only satellite collects cluster group")

 local distant = collect_groups_in_rect(groups, 110, 110, 127, 127)
 assert_eq(#distant, 0, "distant rect excludes cluster group")
end)

run_test("rising cluster with satellites renders non-circular asymmetric contour", function()
 local c = make_cluster(64, 96, 11, 1.0, 0.1, 3)
 for t = 1, 30 do
  c.temp = 1.0
  update_cluster(c)
 end

 local cy = flr(c.y + 0.5)
 local bare_balls = {make_field_ball(c.x, c.y, c.r, c.r)}
 cls(cfg.bg_col)
 draw_metaballs(bare_balls)
 local bare_below = 0
 for py = cy + 1, 127 do
  for px = 32, 95 do
   if pget(px, py) != cfg.bg_col then bare_below += 1 end
  end
 end

 local organic_balls = build_metaballs({c}, {})
 cls(cfg.bg_col)
 draw_metaballs(organic_balls)
 local org_above = 0
 local org_below = 0
 for py = 0, cy - 1 do
  for px = 32, 95 do
   if pget(px, py) != cfg.bg_col then org_above += 1 end
  end
 end
 for py = cy + 1, 127 do
  for px = 32, 95 do
   if pget(px, py) != cfg.bg_col then org_below += 1 end
  end
 end

 assert_true(org_below > org_above, "trailing satellites make rising silhouette bottom-heavy")
 assert_true(org_below > bare_below, "organic silhouette differs from bare parent circle")
end)

run_test("passing clusters with satellites bridge smoothly with zero pixel mismatches", function()
 local a = make_cluster(48, 60, 11, 0.9, 0.0, 3)
 local b = make_cluster(74, 60, 11, 0.1, 0.5, 3)
 local groups = build_cluster_groups({a, b})
 _render_rows(0, 127, groups)

 local bridged = false
 for px = 56, 66 do
  if pget(px, 60) != cfg.bg_col then
   bridged = true
   break
  end
 end
 assert_true(bridged, "passing organic clusters bridge across gap")
 assert_eq(_count_grp_mismatches(24, 32, 99, 87, groups), 0, "cluster-culled render matches exact eval_groups_field across bridge")
end)

run_test("tighter cubic falloff shrinks air-gap bridging while preserving close merges", function()
 local far_a = make_field_ball(47, 64, 12)
 local far_b = make_field_ball(81, 64, 12)
 assert_true(eval_field(64, 64, {far_a, far_b}) < cfg.t_rim, "no midair bridge at ~2.83r separation")

 local near_a = make_field_ball(50, 64, 12)
 local near_b = make_field_ball(78, 64, 12)
 assert_true(eval_field(64, 64, {near_a, near_b}) >= cfg.t_rim, "close pair still bridges at ~2.33r")
end)

run_test("small satellite renders with zero mismatches at 8x8 edge-poking offsets", function()
 local cases = {
  {35.5, 27.6},
  {35.5, 35.5}
 }
 for pos in all(cases) do
  local balls = {make_field_ball(pos[1], pos[2], cfg.sat_r_min)}
  cls(cfg.bg_col)
  draw_metaballs(balls)
  assert_eq(_count_mismatches(24, 20, 47, 47, balls), 0, "zero mismatches for sat_r_min at (" .. pos[1] .. "," .. pos[2] .. ")")
 end
end)

run_test("contact hysteresis keeps near misses crisp, fuses stuck pairs, and ramps smoothly", function()
 local a = make_cluster(50, 50, 12, 0.5, 0, 0)
 local b = make_cluster(78, 50, 12, 0.5, 0, 0)

 local g_max = build_cluster_groups({a, b})
 local f_max = eval_groups_field(64, 50, g_max, nil)
 assert_true(f_max < cfg.t_rim, "unstuck midair pair stays below rim at midpoint")
 _render_rows(32, 71, g_max)
 assert_eq(pget(64, 50), cfg.bg_col, "unstuck pair leaves background gap")

 a.stick[b], b.stick[a] = 1, 1
 local g_sum = build_cluster_groups({a, b})
 local f_sum = eval_groups_field(64, 50, g_sum, nil)
 assert_true(f_sum >= cfg.t_rim, "fused pair bridges above rim at midpoint")
 _render_rows(32, 71, g_sum)
 assert_true(pget(64, 50) != cfg.bg_col, "fused pair renders connected bridge via flat sum")

 a.stick[b], b.stick[a] = 0.5, 0.5
 local g_half = build_cluster_groups({a, b})
 local f_half = eval_groups_field(64, 50, g_half, nil)
 assert_true(f_half > f_max and f_half < f_sum, "partial stick interpolates strictly between max and sum")
 _render_rows(32, 71, g_half)
 assert_eq(_count_grp_mismatches(32, 32, 95, 71, g_half), 0, "partial stick renders with zero mismatches")
end)

run_test("three overlapping clusters with mixed stick match eval_groups_field", function()
 local a = make_cluster(48, 56, 12, 0.5, 0, 0)
 local b = make_cluster(74, 56, 12, 0.5, 0, 0)
 local c = make_cluster(61, 42, 11, 0.5, 0, 0)
 a.stick[b], b.stick[a] = 1, 1
 local groups = build_cluster_groups({a, b, c})
 _render_rows(16, 87, groups)
 assert_eq(_count_grp_mismatches(24, 16, 99, 87, groups), 0, "mixed 3-cluster stick renders with zero mismatches")
end)

run_test("intra-cluster parent and satellite still sum in midair", function()
 local c = make_cluster(64, 50, 10, 0.5, 0, 1)
 c.sats[1].x = 80
 c.sats[1].y = 50
 c.sats[1].r = 6
 update_cluster_bbox(c)
 local groups = build_cluster_groups({c})
 local pb = make_field_ball(64, 50, 10)
 local sb = make_field_ball(80, 50, 6)
 local fp = ball_field(73, 50, pb)
 local fs = ball_field(73, 50, sb)
 local f_grp = eval_groups_field(73, 50, groups, nil)
 assert_near(f_grp, fp + fs, 0.002, "intra-cluster balls sum in midair")
 assert_true(f_grp > max(fp, fs), "intra-cluster sum exceeds max of parent and satellite")
end)

run_test("midair crease renders with zero mismatches and no false solid-core fill", function()
 local a = make_cluster(50, 52, 12, 0.5, 0, 0)
 local b = make_cluster(76, 52, 12, 0.5, 0, 0)
 local groups = build_cluster_groups({a, b})
 _render_rows(32, 71, groups)
 assert_eq(pget(63, 52), cfg.bg_col, "midair crease stays background with no false solid fill")
 assert_eq(_count_grp_mismatches(32, 32, 95, 71, groups), 0, "midair crease matches exact eval_groups_field pixel-for-pixel")
end)
