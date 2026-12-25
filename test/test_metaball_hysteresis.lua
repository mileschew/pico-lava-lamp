-- test_metaball_hysteresis: unit tests for super-groups, creases, and unmerge ramps

local function _render_rows(y0, y1, g)
 cls(cfg.bg_col)
 for r = y0, y1, cfg.block_size do
  render_metaball_row(r, min(r + cfg.block_size - 1, y1), g, nil)
 end
end

run_test("super-group merging collapses fused pair plus third cluster to two groups cleanly", function()
 local a = make_cluster(48, 56, 12, 0.5, 0, 0)
 local b = make_cluster(74, 56, 12, 0.5, 0, 0)
 local c = make_cluster(61, 42, 11, 0.5, 0, 0)
 a.stick[b], b.stick[a] = 1, 1
 local groups = build_cluster_groups({a, b, c})
 assert_eq(#groups, 2, "fused pair merges into one super-group")
 _render_rows(16, 87, groups)
 assert_eq(_count_grp_mismatches_tol(24, 16, 99, 87, groups, nil, 0.12), 0, "super-group render within bilinear tolerance")
 assert_true(_count_grp_mismatches(24, 16, 99, 87, groups) <= 80, "super-group render has low bilinear mismatch count")
end)

run_test("three overlapping clusters with partial stick exercise _mix_blk with zero mismatches", function()
 local a = make_cluster(48, 56, 12, 0.5, 0, 0)
 local b = make_cluster(74, 56, 12, 0.5, 0, 0)
 local c = make_cluster(61, 42, 11, 0.5, 0, 0)
 a.stick[b], b.stick[a] = 0.5, 0.5
 local groups = build_cluster_groups({a, b, c})
 assert_eq(#groups, 3, "partial stick must not merge into super-group")
 _render_rows(16, 87, groups)
 assert_eq(_count_grp_mismatches(48, 32, 79, 63, groups), 0, "partial 3-cluster _mix_blk overlap exact 1x1")
 assert_eq(_count_grp_mismatches_tol(24, 16, 99, 87, groups, nil, 0.12), 0, "partial 3-cluster outer region within bilinear tolerance")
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
 assert_eq(_count_grp_mismatches(56, 40, 71, 63, groups), 0, "midair crease overlap band matches exact eval_groups_field")
 assert_eq(_count_grp_mismatches_tol(32, 32, 95, 71, groups, nil, 0.12), 0, "midair crease outer region within bilinear tolerance")
end)

run_test("fused pair interpolates bilinearly while unstuck pair keeps exact crease", function()
 local a = make_cluster(50, 52, 12, 0.5, 0, 0)
 local b = make_cluster(76, 52, 12, 0.5, 0, 0)
 local g_max = build_cluster_groups({a, b})
 _render_rows(32, 71, g_max)
 assert_eq(pget(63, 52), cfg.bg_col, "unstuck crease stays unbridged")
 assert_eq(_count_grp_mismatches(56, 40, 71, 63, g_max), 0, "unstuck overlap uses exact 1x1")

 a.stick[b], b.stick[a] = 1, 1
 local g_sum = build_cluster_groups({a, b})
 _render_rows(32, 71, g_sum)
 assert_true(pget(63, 52) != cfg.bg_col, "fused pair bridges smoothly")
 assert_eq(_count_grp_mismatches_tol(32, 32, 95, 71, g_sum, nil, 0.12), 0, "fused pair bilinear within tolerance")
 assert_true(_count_grp_mismatches(32, 32, 95, 71, g_sum) <= 35, "fused pair low bilinear mismatch count")
end)

run_test("un-fusing pair with trailing satellite ramps field smoothly without render mismatches", function()
 local a = make_cluster(44, 60, 12, 0.5, 0, 1)
 local b = make_cluster(82, 60, 12, 0.5, 0, 1) -- dist = 38 > 24 * 1.55 = 37.2
 a.sats[1].x, a.sats[1].y, a.sats[1].r = 38, 60, 6
 b.sats[1].x, b.sats[1].y, b.sats[1].r = 60, 60, 6
 update_cluster_bbox(a)
 update_cluster_bbox(b)
 a.stick[b], b.stick[a] = 1, 1

 local dist = safe_dist(b.x - a.x, b.y - a.y)
 local f_start = eval_groups_field(54, 60, build_cluster_groups({a, b}), nil)
 local prev_f = f_start
 local checked_mid = false
 local max_steps = ceil(1 / cfg.stick_unmerge_rate) + 1
 for t = 1, max_steps do
  update_pair_stick(a, b, dist)
  local groups = build_cluster_groups({a, b})
  local f = eval_groups_field(54, 60, groups, nil)
  assert_true(f <= prev_f + 0.0005, "un-fusing field ramps down monotonically")
  if not checked_mid and a.stick[b] != nil and a.stick[b] < 1 then
   _render_rows(40, 79, groups)
   assert_eq(_count_grp_mismatches(48, 48, 63, 71, groups), 0, "mid-unmerge overlap band renders exact 1x1")
   assert_eq(_count_grp_mismatches_tol(40, 48, 71, 71, groups, nil, 0.12), 0, "mid-unmerge outer region within bilinear tolerance")
   checked_mid = true
  end
  prev_f = f
  if a.stick[b] == nil then break end
 end
 assert_true(checked_mid, "exercised intermediate unmerge render step")
 assert_eq(a.stick[b], nil, "pair fully detaches at end of ramp")
 assert_true(prev_f < f_start, "field strictly drops from fused to detached")
end)