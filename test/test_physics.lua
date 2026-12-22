-- test_physics: unit tests for thermal physics and cluster schema

run_test("cfg defaults are sane", function()
 assert_eq(cfg.bg_col, 0, "bg_col should be black (0)")
 assert_true(cfg.cool_zone_y < cfg.mid_cool_zone_y, "top cool zone must be above mid cool zone")
 assert_true(cfg.mid_cool_zone_y < cfg.heat_zone_y, "mid cool zone must be above heat zone")
 assert_true(cfg.mid_cool_rate > 0 and cfg.mid_cool_rate < cfg.cool_rate, "mid cool rate must be positive and smaller than cool rate")
 assert_true(cfg.cull_mult > 0 and cfg.cull_mult <= cfg.bbox_mult, "cull_mult must be positive and <= bbox_mult")
 assert_true(cfg.bottom_center_force > 0, "bottom_center_force must be positive")
 assert_true(cfg.top_edge_force > 0, "top_edge_force must be positive")
 assert_true(cfg.top_edge_force < cfg.bottom_center_force, "top_edge_force must be smaller than bottom_center_force")
 assert_true(cfg.sat_min_count >= 1 and cfg.sat_max_count > cfg.sat_min_count, "sat min/max counts must be valid")
 assert_true(cfg.sat_transfer_margin > 0 and cfg.sat_transfer_margin < 1, "sat_transfer_margin must be in (0, 1)")
 assert_true(cfg.sat_transfer_cd > 0, "sat_transfer_cd must be positive")
 assert_true(cfg.sat_orbit_lerp > 0 and cfg.sat_orbit_lerp <= 1, "sat_orbit_lerp must be in (0, 1]")
 assert_true(cfg.stick_unmerge_rate > 0 and cfg.stick_unmerge_rate <= 1, "stick_unmerge_rate must be in (0, 1]")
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

run_test("init_physics spawns varied clusters within bounds", function()
 init_physics()
 assert_eq(#clusters, #cfg.cluster_seeds)
 assert_true(#clusters >= 3 and #clusters <= 6, "must spawn 3-6 clusters")

 local radii = {}
 local temps = {}
 local distinct_r = 0
 local distinct_t = 0
 for c in all(clusters) do
  if not radii[c.r] then
   radii[c.r] = true
   distinct_r += 1
  end
  if not temps[c.temp] then
   temps[c.temp] = true
   distinct_t += 1
  end
  assert_true(c.x >= cfg.min_x + c.r and c.x <= cfg.max_x - c.r, "seed x in bounds")
  assert_true(c.y >= cfg.min_y + c.r and c.y <= cfg.max_y - c.r, "seed y in bounds")
 end

 assert_true(distinct_r >= 2, "must have varied radii")
 assert_true(distinct_t >= 2, "must have varied starting temps")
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

run_test("mid cooling zone applies gentler cool rate and clamps at 0", function()
 local mid_y = flr((cfg.cool_zone_y + cfg.mid_cool_zone_y) / 2)
 local c = make_cluster(64, mid_y, 12, 0.5)
 update_cluster_temp(c)
 assert_near(c.temp, 0.5 - cfg.mid_cool_rate)

 local b = make_cluster(64, cfg.cool_zone_y, 12, 0.5)
 update_cluster_temp(b)
 assert_near(b.temp, 0.5 - cfg.mid_cool_rate)

 c.temp = 0.0005
 update_cluster_temp(c)
 assert_eq(c.temp, 0)
end)

run_test("neutral middle zone leaves temp unchanged", function()
 local neutral_y = flr((cfg.mid_cool_zone_y + cfg.heat_zone_y) / 2)
 local c = make_cluster(64, neutral_y, 12, 0.42)
 update_cluster_temp(c)
 assert_eq(c.temp, 0.42)

 local b = make_cluster(64, cfg.mid_cool_zone_y, 12, 0.42)
 update_cluster_temp(b)
 assert_eq(b.temp, 0.42)
end)

run_test("mid cooling zone turns moderate rising blob around before top", function()
 local c = make_cluster(64, cfg.mid_cool_zone_y, 12, 0.70)
 local min_y_seen = c.y
 for i = 1, 250 do
  update_cluster(c)
  if c.y < min_y_seen then min_y_seen = c.y end
 end
 assert_true(min_y_seen < cfg.mid_cool_zone_y, "must enter mid cooling zone")
 assert_true(min_y_seen > cfg.cool_zone_y, "must turn around before top cooling zone")
 assert_true(c.temp < 0.5, "must cool below neutral buoyancy")
 assert_true(c.vy > 0, "must be descending after turnaround")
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

run_test("safe_dist avoids fixed-point overflow at max screen separation", function()
 assert_near(safe_dist(3, 4), 5, 0.01)
 assert_eq(safe_dist(0, 0), 0)

 local d127 = safe_dist(127, 127)
 assert_true(d127 > 0, "max screen dist must stay positive")
 assert_near(d127, 179.605, 0.05)

 local d128 = safe_dist(128, 128)
 assert_true(d128 > 0, "128x128 dist must stay positive")
 assert_near(d128, 181.019, 0.05)
end)

run_test("repel_pair separates overlapping clusters symmetrically", function()
 local a = make_cluster(60, 64, 12, 0.5)
 local b = make_cluster(70, 64, 12, 0.5)
 repel_pair(a, b)
 assert_true(a.vx < 0, "left cluster pushed left")
 assert_true(b.vx > 0, "right cluster pushed right")
 assert_near(a.vx, -b.vx, 0.0005, "symmetric horizontal repulsion")
 assert_eq(a.vy, 0)
 assert_eq(b.vy, 0)
end)

run_test("repel_pair does not push distant clusters or overflow", function()
 local a = make_cluster(0, 0, 12, 0.5)
 local b = make_cluster(127, 127, 12, 0.5)
 repel_pair(a, b)
 assert_eq(a.vx, 0)
 assert_eq(a.vy, 0)
 assert_eq(b.vx, 0)
 assert_eq(b.vy, 0)
end)

run_test("repel_pair handles coincident anchors safely", function()
 local a = make_cluster(64, 64, 12, 0.5)
 local b = make_cluster(64, 64, 12, 0.5)
 repel_pair(a, b)
 assert_true(a.vx < 0, "coincident left push")
 assert_true(b.vx > 0, "coincident right push")
end)

run_test("multi-cluster 600-tick simulation stays bounded and wanders", function()
 init_physics()
 local init_x = {}
 local moved_x = {}
 for i, c in ipairs(clusters) do
  init_x[i] = c.x
  moved_x[i] = false
 end

 for t = 1, 600 do
  update_physics()
  for i, c in ipairs(clusters) do
   assert_true(c.x >= cfg.min_x + c.r and c.x <= cfg.max_x - c.r, "x in bounds")
   assert_true(c.y >= cfg.min_y + c.r and c.y <= cfg.max_y - c.r, "y in bounds")
   assert_true(c.temp >= 0 and c.temp <= 1, "temp in [0, 1]")
   if abs(c.x - init_x[i]) > 0.5 then
    moved_x[i] = true
   end
  end
 end

 for i = 1, #clusters do
  assert_true(moved_x[i], "cluster must drift horizontally")
 end
end)

run_test("cluster bbox initializes and updates on movement", function()
 local c = make_cluster(40, 50, 12, 0.8)
 assert_true(c.bbox != nil, "bbox must initialize on make_cluster")
 local m = min(cfg.cull_mult or cfg.bbox_mult, cfg.bbox_mult)
 local exp_x0, exp_y0 = c.x - c.r * m, c.y - c.r * m
 local exp_x1, exp_y1 = c.x + c.r * m, c.y + c.r * m
 for s in all(c.sats) do
  exp_x0 = min(exp_x0, s.x - s.r * m)
  exp_y0 = min(exp_y0, s.y - s.r * m)
  exp_x1 = max(exp_x1, s.x + s.r * m)
  exp_y1 = max(exp_y1, s.y + s.r * m)
 end
 assert_eq(c.bbox.x0, flr(exp_x0), "initial bbox x0 matches union")
 assert_eq(c.bbox.y0, flr(exp_y0), "initial bbox y0 matches union")
 assert_eq(c.bbox.x1, ceil(exp_x1), "initial bbox x1 matches union")
 assert_eq(c.bbox.y1, ceil(exp_y1), "initial bbox y1 matches union")

 local prev_y0 = c.bbox.y0
 for t = 1, 20 do
  update_cluster(c)
 end
 assert_true(c.bbox.y0 < prev_y0, "bbox moves upward with rising cluster")

 exp_x0, exp_y0 = c.x - c.r * m, c.y - c.r * m
 exp_x1, exp_y1 = c.x + c.r * m, c.y + c.r * m
 for s in all(c.sats) do
  exp_x0 = min(exp_x0, s.x - s.r * m)
  exp_y0 = min(exp_y0, s.y - s.r * m)
  exp_x1 = max(exp_x1, s.x + s.r * m)
  exp_y1 = max(exp_y1, s.y + s.r * m)
 end
 assert_eq(c.bbox.x0, flr(exp_x0), "updated bbox x0 matches union")
 assert_eq(c.bbox.y0, flr(exp_y0), "updated bbox y0 matches union")
 assert_eq(c.bbox.x1, ceil(exp_x1), "updated bbox x1 matches union")
 assert_eq(c.bbox.y1, ceil(exp_y1), "updated bbox y1 matches union")
end)

run_test("init_physics spawns valid satellites per cluster", function()
 init_physics()
 for i, c in ipairs(clusters) do
  local expected = cfg.cluster_seeds[i].sat_count or cfg.sat_count
  assert_true(c.sats != nil, "cluster has sats list")
  assert_true(#c.sats >= 2, "each cluster has at least 2 satellites")
  assert_eq(#c.sats, expected, "satellite count matches seed config")
  for s in all(c.sats) do
   assert_true(s.r < c.r, "satellite smaller than parent")
   assert_true(s.r >= cfg.sat_r_min, "satellite respects sat_r_min")
   assert_true(s.k > 0, "satellite spring stiffness positive")
   assert_true(s.orbit_r > 0, "satellite orbit radius positive")
   assert_true(s.orbit_speed != 0, "satellite orbit speed non-zero")
   assert_true(s.x >= cfg.min_x + s.r and s.x <= cfg.max_x - s.r, "sat x in bounds")
   assert_true(s.y >= cfg.min_y + s.r and s.y <= cfg.max_y - s.r, "sat y in bounds")
  end
 end
end)

run_test("satellites follow moved parent sluggishly and drift offsets", function()
 local c = make_cluster(64, 64, 12, 0.5, 0, 2)
 local s = c.sats[1]
 local start_ox, start_oy = s.ox, s.oy
 c.x = 90
 c.y = 40
 local target_x = c.x + s.ox
 local target_y = c.y + s.oy
 local d0 = safe_dist(target_x - s.x, target_y - s.y)

 update_cluster_satellites(c)
 local d1 = safe_dist(c.x + s.ox - s.x, c.y + s.oy - s.y)
 assert_true(d1 < d0, "satellite moves toward parent target")
 assert_true(d1 > d0 * 0.5, "sluggish spring does not teleport to target in 1 tick")

 for t = 1, 15 do
  update_cluster_satellites(c)
 end
 assert_true(abs(s.ox - start_ox) > 0.05 or abs(s.oy - start_oy) > 0.05, "local offset drifts over ticks")

 local prev_dist = safe_dist(c.x + s.ox - s.x, c.y + s.oy - s.y)
 for t = 1, 80 do
  update_cluster_satellites(c)
 end
 local end_dist = safe_dist(c.x + s.ox - s.x, c.y + s.oy - s.y)
 assert_true(end_dist < prev_dist, "damped spring settles without runaway oscillation")
end)

run_test("satellites clamp to all 4 screen walls and stay bounded over 600 ticks", function()
 local c = make_cluster(64, 64, 12, 0.5, 0, 1)
 local s = c.sats[1]

 s.x = cfg.min_x - 10
 s.vx = -2
 clamp_satellite_bounds(s)
 assert_eq(s.x, cfg.min_x + s.r)
 assert_eq(s.vx, 0)

 s.x = cfg.max_x + 10
 s.vx = 2
 clamp_satellite_bounds(s)
 assert_eq(s.x, cfg.max_x - s.r)
 assert_eq(s.vx, 0)

 s.y = cfg.min_y - 10
 s.vy = -2
 clamp_satellite_bounds(s)
 assert_eq(s.y, cfg.min_y + s.r)
 assert_eq(s.vy, 0)

 s.y = cfg.max_y + 10
 s.vy = 2
 clamp_satellite_bounds(s)
 assert_eq(s.y, cfg.max_y - s.r)
 assert_eq(s.vy, 0)

 init_physics()
 for t = 1, 600 do
  update_physics()
  for cl in all(clusters) do
   for sat in all(cl.sats) do
    assert_true(sat.x >= cfg.min_x + sat.r and sat.x <= cfg.max_x - sat.r, "sat x in bounds")
    assert_true(sat.y >= cfg.min_y + sat.r and sat.y <= cfg.max_y - sat.r, "sat y in bounds")
   end
  end
 end
end)

run_test("combined cluster bbox expands to enclose distant satellite reach", function()
 local c = make_cluster(50, 50, 10, 0.5, 0, 2)
 c.sats[1].x = 76
 c.sats[1].y = 70
 update_cluster_bbox(c)
 local sr = c.sats[1].r * min(cfg.cull_mult or cfg.bbox_mult, cfg.bbox_mult)
 assert_eq(c.bbox.x1, ceil(76 + sr), "bbox x1 encloses satellite reach")
 assert_eq(c.bbox.y1, ceil(70 + sr), "bbox y1 encloses satellite reach")
end)

run_test("rising cluster forms trailing tail while staying connected", function()
 local c = make_cluster(64, 104, 11, 1.0, 0.0, 3)
 for t = 1, 35 do
  c.temp = 1.0
  update_cluster(c)
 end
 local avg_y = 0
 for s in all(c.sats) do
  avg_y += s.y
  local d = safe_dist(s.x - c.x, s.y - c.y)
  assert_true(d < (c.r + s.r) * 1.4, "satellite stays connected within metaball reach")
 end
 avg_y /= #c.sats
 assert_true(avg_y > c.y, "rising satellites trail below rising parent")
end)

run_test("resting clusters at ceiling and floor squish horizontally", function()
 local top_c = make_cluster(64, cfg.min_y + 11, 11, 1.0, 0.25, 3)
 for t = 1, 120 do
  top_c.temp = 1.0
  update_cluster(top_c)
 end
 local min_x, max_x = top_c.x - top_c.r, top_c.x + top_c.r
 local min_y, max_y = top_c.y - top_c.r, top_c.y + top_c.r
 for s in all(top_c.sats) do
  min_x = min(min_x, s.x - s.r)
  max_x = max(max_x, s.x + s.r)
  min_y = min(min_y, s.y - s.r)
  max_y = max(max_y, s.y + s.r)
  assert_true(s.y >= cfg.min_y + s.r, "ceiling sat stays in bounds")
 end
 assert_true((max_x - min_x) > (max_y - min_y), "ceiling cluster squishes wider than tall")

 local bot_c = make_cluster(64, cfg.max_y - 11, 11, 0.0, 0.25, 3)
 for t = 1, 120 do
  bot_c.temp = 0.0
  update_cluster(bot_c)
 end
 min_x, max_x = bot_c.x - bot_c.r, bot_c.x + bot_c.r
 min_y, max_y = bot_c.y - bot_c.r, bot_c.y + bot_c.r
 for s in all(bot_c.sats) do
  min_x = min(min_x, s.x - s.r)
  max_x = max(max_x, s.x + s.r)
  min_y = min(min_y, s.y - s.r)
  max_y = max(max_y, s.y + s.r)
  assert_true(s.y <= cfg.max_y - s.r, "floor sat stays in bounds")
 end
 assert_true((max_x - min_x) > (max_y - min_y), "floor cluster squishes wider than tall")
end)

run_test("height-gated repulsion widens reach midair while leaving bottom pool tight", function()
 local mid_a = make_cluster(49, 60, 12, 0.5)
 local mid_b = make_cluster(79, 60, 12, 0.5)
 repel_pair(mid_a, mid_b)
 assert_true(mid_a.vx < 0 and mid_b.vx > 0, "midair pair repels at 1.25 * (r1 + r2)")

 local bot_a = make_cluster(49, 110, 12, 0.5)
 local bot_b = make_cluster(79, 110, 12, 0.5)
 repel_pair(bot_a, bot_b)
 assert_eq(bot_a.vx, 0, "bottom pair does not repel beyond base margin")
 assert_eq(bot_b.vx, 0, "bottom pair does not repel beyond base margin")
end)

run_test("height-gated repulsion ramps strength between bottom zone and midair", function()
 local bot_a = make_cluster(56, 110, 12, 0.5)
 local bot_b = make_cluster(72, 110, 12, 0.5)
 repel_pair(bot_a, bot_b)

 local ramp_a = make_cluster(56, 84, 12, 0.5)
 local ramp_b = make_cluster(72, 84, 12, 0.5)
 repel_pair(ramp_a, ramp_b)

 local mid_a = make_cluster(56, 60, 12, 0.5)
 local mid_b = make_cluster(72, 60, 12, 0.5)
 repel_pair(mid_a, mid_b)

 local bot_push = abs(bot_a.vx)
 local ramp_push = abs(ramp_a.vx)
 local mid_push = abs(mid_a.vx)
 assert_true(bot_push > 0, "bottom pair pushes when overlapping")
 assert_true(ramp_push > bot_push, "ramp band pushes harder than bottom zone")
 assert_true(mid_push > ramp_push, "midair pushes harder than ramp band")
end)

run_test("repel_pair remains symmetric across different cluster heights", function()
 local a = make_cluster(60, 70, 12, 0.5)
 local b = make_cluster(66, 92, 12, 0.5)
 repel_pair(a, b)
 assert_true(a.vx < 0 and b.vx > 0, "horizontal separation stays opposing")
 assert_true(a.vy < 0 and b.vy > 0, "vertical separation stays opposing")
 assert_near(a.vx, -b.vx, 0.0005, "vx symmetric across height band")
 assert_near(a.vy, -b.vy, 0.0005, "vy symmetric across height band")
end)

run_test("contact hysteresis ignores near misses, fuses on contact, and holds while separating", function()
 local a = make_cluster(49, 60, 12, 0.5)
 local b = make_cluster(79, 60, 12, 0.5) -- dist = 30 = 1.25 * (r1 + r2)
 repel_pair(a, b)
 assert_eq(a.stick[b], nil, "approaching midair pair does not stick")
 assert_eq(b.stick[a], nil, "stick map stays symmetric")

 local c = make_cluster(54, 60, 12, 0.5)
 local d = make_cluster(74, 60, 12, 0.5) -- dist = 20 < 1.12 * 24
 for t = 1, 10 do
  repel_pair(c, d)
 end
 assert_eq(c.stick[d], 1, "touching pair ramps symmetrically to full fuse")
 assert_eq(d.stick[c], 1, "partner stick matches")

 d.x = 54 + 32.4 -- 1.35 * (r1 + r2)
 repel_pair(c, d)
 assert_eq(c.stick[d], 1, "separating fused pair holds stick inside hysteresis band")

 d.x = 54 + 24 * cfg.stick_merge_out + 0.1 -- past stick_merge_out (avoid 16.16 rounding below threshold)
 repel_pair(c, d)
 assert_true(c.stick[d] != nil and c.stick[d] < 1 and c.stick[d] > 0, "pair ramps down gradually past stick_merge_out")
 assert_near(c.stick[d], 1 - cfg.stick_unmerge_rate, 0.001, "first unmerge tick steps by stick_unmerge_rate")
 assert_eq(c.stick[d], d.stick[c], "partner stick ramps symmetrically")

 local mid_s = c.stick[d]
 d.x = 54 + 32.4 -- re-enter inside stick_merge_out mid-unmerge
 repel_pair(c, d)
 assert_true(c.stick[d] > mid_s, "re-entering hysteresis band ramps stick back up")

 -- Now detach cleanly all the way to nil
 d.x = 54 + 24 * cfg.stick_merge_out + 0.1
 local prev_s = c.stick[d]
 local max_steps = ceil(1 / cfg.stick_unmerge_rate) + 1
 for t = 1, max_steps do
  repel_pair(c, d)
  local cur_s = c.stick[d]
  if cur_s == nil then break end
  assert_true(cur_s < prev_s, "stick decreases monotonically while separating")
  assert_eq(cur_s, d.stick[c], "partner stick matches during ramp-down")
  prev_s = cur_s
 end
 assert_eq(c.stick[d], nil, "pair resets stick cleanly to nil once detached")
 assert_eq(d.stick[c], nil, "partner stick resets cleanly to nil")

 local p1 = make_cluster(48, 110, 12, 0.5)
 local p2 = make_cluster(80, 110, 12, 0.5) -- dist = 32 < 1.55 * 24, bottom zone
 repel_pair(p1, p2)
 assert_true(p1.stick[p2] != nil and p1.stick[p2] > 0, "bottom-zone pair fuses within stick_merge_out")
end)

run_test("wall_horizontal_force pulls bottom blobs to center, pushes top blobs out, and is zero midair", function()
 local center_x = (cfg.min_x + cfg.max_x) * 0.5
 local mid_c = make_cluster(24, 64, 12, 0.5)
 assert_eq(wall_horizontal_force(mid_c), 0, "midair cluster has no wall horizontal force")

 local bot_y = cfg.max_y - 12
 local bot_l = make_cluster(24, bot_y, 12, 0)
 local bot_r = make_cluster(103, bot_y, 12, 0)
 local bot_near = make_cluster(center_x - 6, bot_y, 12, 0)
 local bot_mid = make_cluster(center_x, bot_y, 12, 0)
 local fl = wall_horizontal_force(bot_l)
 local fr = wall_horizontal_force(bot_r)
 assert_near(fl, cfg.bottom_center_force, 0.0001, "bottom left pulls right at full force")
 assert_near(fr, -cfg.bottom_center_force, 0.0001, "bottom right pulls left at full force")
 assert_near(wall_horizontal_force(bot_near), cfg.bottom_center_force * 0.5, 0.0001, "bottom force tapers smoothly near center")
 assert_eq(wall_horizontal_force(bot_mid), 0, "bottom center has zero force")

 local top_y = cfg.min_y + 12
 local top_l = make_cluster(50, top_y, 12, 1)
 local top_r = make_cluster(77, top_y, 12, 1)
 local top_mid = make_cluster(center_x, top_y, 12, 1)
 local tl = wall_horizontal_force(top_l)
 local tr = wall_horizontal_force(top_r)
 assert_near(tl, -cfg.top_edge_force, 0.0001, "top left pushes left")
 assert_near(tr, cfg.top_edge_force, 0.0001, "top right pushes right")
 assert_eq(wall_horizontal_force(top_mid), 0, "top exact center has zero force")
 assert_true(abs(tl) < abs(fl), "top outward force is smaller than bottom inward force")
end)

run_test("bottom contact drifts clusters inward and top contact spreads clusters outward", function()
 local bot_l = make_cluster(24, cfg.max_y - 12, 12, 0, 0.25)
 local bot_r = make_cluster(103, cfg.max_y - 12, 12, 0, 0.25)
 for t = 1, 40 do
  bot_l.temp = 0
  bot_r.temp = 0
  update_cluster(bot_l)
  update_cluster(bot_r)
 end
 assert_true(bot_l.x > 24, "bottom left cluster drifts inward")
 assert_true(bot_r.x < 103, "bottom right cluster drifts inward")

 local top_l = make_cluster(50, cfg.min_y + 12, 12, 1, 0.25)
 local top_r = make_cluster(77, cfg.min_y + 12, 12, 1, 0.25)
 for t = 1, 40 do
  top_l.temp = 1
  top_r.temp = 1
  update_cluster(top_l)
  update_cluster(top_r)
 end
 assert_true((top_r.x - top_l.x) > (77 - 50), "top clusters spread outward")
end)

run_test("transfer_satellite moves ownership, re-anchors angle across all quadrants, and updates bboxes", function()
 local src = make_cluster(40, 64, 20, 0.5, 0, 2)
 local dst = make_cluster(70, 64, 10, 0.5, 0, 2)
 local sat = src.sats[1]

 assert_true(not transfer_satellite(src, src, sat), "cannot transfer to same cluster")
 assert_true(not transfer_satellite(src, dst, dst.sats[1]), "cannot transfer sat not in src")
 assert_eq(#src.sats, 2, "src count unchanged on invalid transfer")
 assert_eq(#dst.sats, 2, "dst count unchanged on invalid transfer")

 local offsets = {
  {10, 0},
  {0, -10},
  {-10, 0},
  {0, 10},
  {6, -8}
 }
 local a, b = src, dst
 for off in all(offsets) do
  local dx, dy = off[1], off[2]
  sat.x = b.x + dx
  sat.y = b.y + dy
  local prev_a, prev_b = #a.sats, #b.sats
  assert_true(transfer_satellite(a, b, sat), "valid transfer succeeds")
  assert_eq(#a.sats, prev_a - 1, "src count decremented")
  assert_eq(#b.sats, prev_b + 1, "dst count incremented")
  local d = safe_dist(dx, dy)
  assert_near(cos(sat.ang), dx / d, 0.02, "re-anchored cos(ang) aligns with dx")
  assert_near(sin(sat.ang), dy / d, 0.02, "re-anchored sin(ang) aligns with dy")
  assert_near(sat.target_orbit_r, b.r * sat.o_scale, 0.001, "target_orbit_r scales to dst.r")
  assert_eq(sat.transfer_cd, cfg.sat_transfer_cd, "transfer_cd initialized")
  local m = min(cfg.cull_mult or cfg.bbox_mult, cfg.bbox_mult)
  local sr = sat.r * m
  assert_true(b.bbox.x0 <= flr(sat.x - sr) and b.bbox.x1 >= ceil(sat.x + sr), "dst bbox x encloses transferred sat")
  assert_true(b.bbox.y0 <= flr(sat.y - sr) and b.bbox.y1 >= ceil(sat.y + sr), "dst bbox y encloses transferred sat")
  a, b = b, a
 end
end)

run_test("update_satellite lerps orbit_r to target_orbit_r and decays transfer_cd to zero", function()
 local src = make_cluster(40, 64, 20, 0.5, 0, 2)
 local dst = make_cluster(70, 64, 10, 0.5, 0, 2)
 local sat = src.sats[1]
 local start_orbit_r = sat.orbit_r
 assert_true(transfer_satellite(src, dst, sat), "transfer succeeds")
 assert_true(sat.orbit_r > sat.target_orbit_r, "orbit_r starts larger than smaller dst target")

 update_satellite(dst, sat, 0)
 assert_true(sat.orbit_r < start_orbit_r, "orbit_r moved toward target_orbit_r")
 assert_true(sat.orbit_r > sat.target_orbit_r, "orbit_r lerps gradually instead of snapping")
 assert_eq(sat.transfer_cd, cfg.sat_transfer_cd - 1, "transfer_cd decrements each tick")

 local ticks = max(120, cfg.sat_transfer_cd + 10)
 for t = 1, ticks do
  update_satellite(dst, sat, 0)
 end
 assert_eq(sat.orbit_r, sat.target_orbit_r, "orbit_r converges to target_orbit_r")
 assert_eq(sat.transfer_cd, 0, "transfer_cd clamps at zero")
end)

run_test("transfer_satellites ignores non-fused pairs and transfers fused satellites past hysteresis", function()
 local a = make_cluster(44, 64, 12, 0.5, 0, 3)
 local b = make_cluster(64, 64, 12, 0.5, 0, 3)
 local s1 = a.sats[1]
 local s2 = a.sats[2]
 a.sats[3].x, a.sats[3].y = 44, 64
 for s in all(b.sats) do s.x, s.y = 64, 64 end
 s1.x, s1.y = 60, 64
 s2.x, s2.y = 44, 64

 transfer_satellites({a, b})
 assert_eq(#a.sats, 3, "non-fused nil stick pair must not transfer")
 assert_eq(#b.sats, 3, "non-fused nil stick pair receiver unchanged")

 a.stick[b], b.stick[a] = 0.5, 0.5
 transfer_satellites({a, b})
 assert_eq(#a.sats, 3, "partially fused pair must not transfer")
 assert_eq(#b.sats, 3, "partially fused pair receiver unchanged")

 a.stick[b], b.stick[a] = 1, 1
 s1.x, s1.y = 54.5, 64 -- da = 10.5, db = 9.5, ratio ~0.905 >= 0.85
 transfer_satellites({a, b})
 assert_eq(#a.sats, 3, "hysteresis blocks transfer near midpoint")
 assert_eq(#b.sats, 3, "hysteresis blocks receiver change near midpoint")

 s1.x, s1.y = 62, 64
 s2.x, s2.y = 59, 64
 transfer_satellites({a, b})
 assert_eq(#a.sats, 2, "only one satellite transfers per pair per tick")
 assert_eq(#b.sats, 4, "receiver gains one satellite")
 local found_s1, found_s2 = false, false
 for s in all(b.sats) do
  if s == s1 then found_s1 = true end
  if s == s2 then found_s2 = true end
 end
 assert_true(found_s1, "closest candidate transfers first")
 assert_true(not found_s2, "second candidate waits for next tick")
end)

run_test("transfer_satellites enforces cooldown and min/max satellite count guards", function()
 local a = make_cluster(44, 64, 12, 0.5, 0, 3)
 local b = make_cluster(64, 64, 12, 0.5, 0, 3)
 a.stick[b], b.stick[a] = 1, 1
 for s in all(a.sats) do s.x, s.y = 44, 64 end
 for s in all(b.sats) do s.x, s.y = 64, 64 end
 local s1 = a.sats[1]
 s1.x, s1.y = 62, 64
 transfer_satellites({a, b})
 assert_eq(#a.sats, 2, "initial transfer succeeds")
 assert_eq(#b.sats, 4, "receiver count incremented")
 assert_true(s1.transfer_cd > 0, "cooldown set after transfer")

 s1.x, s1.y = 45, 64
 transfer_satellites({a, b})
 assert_eq(#a.sats, 2, "cooldown prevents ping-pong back to donor")
 assert_eq(#b.sats, 4, "receiver keeps satellite during cooldown")

 local min_a = make_cluster(44, 64, 12, 0.5, 0, cfg.sat_min_count)
 local min_b = make_cluster(64, 64, 12, 0.5, 0, cfg.sat_min_count)
 min_a.stick[min_b], min_b.stick[min_a] = 1, 1
 min_a.sats[1].x, min_a.sats[1].y = 64, 64
 min_b.sats[1].x, min_b.sats[1].y = 64, 64
 transfer_satellites({min_a, min_b})
 assert_eq(#min_a.sats, cfg.sat_min_count, "donor count cannot drop below sat_min_count")
 assert_eq(#min_b.sats, cfg.sat_min_count, "min-count guard blocks transfer")

 local src_c = make_cluster(44, 64, 12, 0.5, 0, 3)
 local full_d = make_cluster(64, 64, 12, 0.5, 0, cfg.sat_max_count)
 src_c.stick[full_d], full_d.stick[src_c] = 1, 1
 for s in all(src_c.sats) do s.x, s.y = 44, 64 end
 for s in all(full_d.sats) do s.x, s.y = 64, 64 end
 src_c.sats[1].x, src_c.sats[1].y = 64, 64
 transfer_satellites({src_c, full_d})
 assert_eq(#src_c.sats, 3, "full receiver prevents donor transfer")
 assert_eq(#full_d.sats, cfg.sat_max_count, "receiver count cannot exceed sat_max_count")
end)

run_test("multi-cluster simulation conserves total satellites and respects count bounds", function()
 init_physics()
 local total0 = 0
 for c in all(clusters) do
  total0 += #c.sats
 end

 for t = 1, 600 do
  update_physics()
  local total = 0
  for c in all(clusters) do
   total += #c.sats
   assert_true(#c.sats >= cfg.sat_min_count and #c.sats <= cfg.sat_max_count, "cluster sat count stays in bounds")
  end
  assert_eq(total, total0, "total satellite count conserved")
 end
end)
