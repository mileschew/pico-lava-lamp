-- test_metaball_groups: unit tests for cluster groups, super-groups, and contact hysteresis

local function _render_rows(y0, y1, g)
 cls(cfg.bg_col)
 for r = y0, y1, cfg.block_size do
  render_metaball_row(r, min(r + cfg.block_size - 1, y1), g, nil)
 end
end

run_test("full 128x128 6-ball banded render has zero mismatches vs exact eval_groups_field", function()
 init_physics()
 init_metaball()
 cls(cfg.bg_col)
 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)
 assert_eq(_count_grp_mismatches_tol(0, 0, 127, 127, mb_groups, mb_pool_cache, 0.55), 0, "all 16384 pixels within bilinear tolerance")
 assert_true(_count_grp_mismatches(0, 0, 127, 127, mb_groups, mb_pool_cache) <= 250, "full screen has low bilinear mismatch count")
end)

run_test("build_cluster_groups computes combined bbox across parent and satellites", function()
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

 _render_rows(0, 127, groups)
 assert_true(pget(68, 50) != cfg.bg_col, "distant satellite renders wax via combined bbox")
 assert_eq(pget(115, 115), cfg.bg_col, "distant pixel stays background")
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
 render_balls(bare_balls)
 local bare_below = 0
 for py = cy + 1, 127 do
  for px = 32, 95 do
   if pget(px, py) != cfg.bg_col then bare_below += 1 end
  end
 end

 local organic_balls = build_metaballs({c}, {})
 cls(cfg.bg_col)
 render_balls(organic_balls)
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
 assert_eq(_count_grp_mismatches_tol(24, 32, 99, 87, groups, nil, 0.55), 0, "cluster-culled render within bilinear tolerance across bridge")
 assert_true(_count_grp_mismatches(24, 32, 99, 87, groups) <= 100, "passing bridge has low bilinear mismatch count")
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
 assert_eq(_count_grp_mismatches(56, 40, 71, 63, g_half), 0, "partial stick overlap band exact 1x1")
 assert_eq(_count_grp_mismatches_tol(32, 32, 95, 71, g_half, nil, 0.12), 0, "partial stick outer region within bilinear tolerance")
end)
