-- test_metaball_opt: unit tests for baked pool buffer, bilinear 4x4, and CPU-budgeted stepping

run_test("baked static pool buffer renders exact pool and skips untouched rows", function()
 clusters = {}
 init_metaball()
 assert_true(mb_pool_baked, "pool buffer baked at init")
 assert_eq(peek(0x5f55), 0x60, "draw page restored after baking pool buffer")

 cls(cfg.bg_col)
 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)
 local pool_only = build_metaballs({}, cfg.base_pool)
 assert_eq(_count_mismatches(0, mb_pool_y0, 127, 127, pool_only), 0, "static pool strip matches exact eval_field")

 cls(7)
 render_metaball_row(mb_pool_y0, min(mb_pool_y0 + cfg.block_size - 1, 127), {}, mb_pool_cache, true)
 assert_eq(pget(0, mb_pool_y0), 7, "baked row with no active items leaves pixels untouched")
 assert_eq(pget(64, mb_pool_y0 + 3), 7, "baked row skips block evaluation at center")
 assert_eq(pget(127, mb_pool_y0), 7, "baked row leaves right edge untouched")
end)

run_test("mixed pool row preserves untouched side blocks and upgrades overlapped center", function()
 clusters = {make_cluster(64, 108, 12, 0.8)}
 init_metaball()
 cls(cfg.bg_col)
 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)

 local pool_only = build_metaballs({}, cfg.base_pool)
 local all_balls = build_metaballs(clusters, cfg.base_pool)
 assert_eq(_count_mismatches(0, mb_pool_y0, 23, 127, pool_only), 0, "untouched left pool blocks match static pool")
 assert_eq(_count_mismatches(104, mb_pool_y0, 127, 127, pool_only), 0, "untouched right pool blocks match static pool")
 assert_eq(_count_mismatches_tol(40, mb_pool_y0, 87, 127, all_balls, 0.55), 0, "overlapped center within bilinear tolerance")
 assert_true(_count_mismatches(40, mb_pool_y0, 87, 127, all_balls) <= 60, "overlapped center has low bilinear mismatch count")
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
  render_balls(balls)
  assert_eq(_count_mismatches_tol(24, 20, 47, 47, balls, 0.55), 0, "sat_r_min within bilinear tolerance at (" .. pos[1] .. "," .. pos[2] .. ")")
  assert_true(_count_mismatches(24, 20, 47, 47, balls) <= 20, "sat_r_min low bilinear mismatch count at (" .. pos[1] .. "," .. pos[2] .. ")")
 end
end)

run_test("bilinear quadrant corners match exact field across dx=4 and dx=3 spans", function()
 local balls = {make_field_ball(62, 54, 12)}
 cls(cfg.bg_col)
 render_balls(balls)
 local offs = {0, 4, 7}
 local bad = 0
 for y0 = 40, 64, 8 do
  for x0 = 48, 72, 8 do
   for oy in all(offs) do
    for ox in all(offs) do
     local px, py = x0 + ox, y0 + oy
     if pget(px, py) != field_color(eval_field(px, py, balls)) then
      bad += 1
     end
    end
   end
  end
 end
 assert_eq(bad, 0, "all 8x8/4x4 lattice corners match exact eval_field")
end)

local function _move_cluster(c, nx, ny)
 c.x, c.y = nx, ny
 for s in all(c.sats) do
  s.x, s.y = nx + s.ox, ny + s.oy
 end
 update_cluster_bbox(c)
end

run_test("budgeted stepping publishes tear-free after full multi-step pass", function()
 clusters = {make_cluster(32, 48, 12, 0.5)}
 init_metaball()
 _move_cluster(clusters[1], 96, 48)
 local zero_cpu = function() return 0 end
 local expected_y = {32, 64, 96, 0}
 for step = 1, 4 do
  local blocks, pub = draw_metaballs_budgeted(64, zero_cpu)
  assert_eq(blocks, 64, "step " .. step .. " advances 64 blocks")
  assert_eq(mb_row_y, expected_y[step], "row cursor position after step " .. step)
  assert_eq(mb_col_x, 0, "col cursor resets to 0 after step " .. step)
  assert_eq(peek(0x5f55), 0x60, "draw page restored after step " .. step)
  if step < 4 then
   assert_eq(pub, false, "not published before pass wraps")
   assert_eq(pget(32, 48), cfg.wax_core_col, "old position remains visible mid-pass")
   assert_eq(pget(96, 48), cfg.bg_col, "new position hidden until publish")
  else
   assert_eq(pub, true, "published on final step")
   assert_eq(pget(96, 48), cfg.wax_core_col, "new position published on wrap")
   assert_eq(pget(32, 48), cfg.bg_col, "old position cleared on wrap")
  end
 end
end)

run_test("budgeted stepping guarantees one block forward progress when over budget", function()
 clusters = {make_cluster(64, 48, 12, 0.5)}
 init_metaball()
 local blocks, pub = draw_metaballs_budgeted(nil, function() return 1.0 end)
 assert_eq(blocks, 1, "at least one block renders even when over budget")
 assert_eq(mb_col_x, cfg.block_size, "col cursor advances by one block")
 assert_eq(mb_row_y, 0, "row cursor stays on row 0")
 assert_eq(pub, false, "pass incomplete after single block")
 assert_eq(peek(0x5f55), 0x60, "draw page restored")
end)

run_test("budgeted stepping cuts off at budget mid-row and preserves pass-start snapshot", function()
 clusters = {make_cluster(32, 48, 12, 0.5)}
 init_metaball()
 _move_cluster(clusters[1], 64, 48)
 local calls = 0
 local budget_fn = function()
  calls += 1
  return calls < 3 and 0.2 or 0.9
 end
 local blocks, pub = draw_metaballs_budgeted(nil, budget_fn)
 assert_eq(blocks, 3, "stops after 3 blocks when budget exceeded")
 assert_eq(mb_col_x, 3 * cfg.block_size, "col cursor pauses at block 3")
 assert_eq(mb_row_y, 0, "row cursor stays at row 0")
 assert_eq(pub, false, "pass not published yet")

 local snap = mb_groups
 _move_cluster(clusters[1], 104, 48)
 blocks, pub = draw_metaballs_budgeted(nil, function() return 0 end)
 assert_true(mb_groups == snap, "pass keeps snapshot from pass start")
 assert_eq(blocks, 253, "finishes remaining 253 blocks")
 assert_eq(pub, true, "remaining blocks publish cleanly")
 assert_eq(mb_row_y, 0, "row cursor wraps back to 0")
 assert_eq(mb_col_x, 0, "col cursor wraps back to 0")
 assert_eq(pget(64, 48), cfg.wax_core_col, "published pass uses pass-start snapshot position")
 assert_eq(pget(104, 48), cfg.bg_col, "mid-pass mutation deferred to next pass")
end)

run_test("budgeted stepping resumes mid-row across active cluster without clearing prior blocks", function()
 clusters = {make_cluster(64, 48, 12, 0.5)}
 init_metaball()
 local blocks, pub = draw_metaballs_budgeted(104, function() return 0 end)
 assert_eq(blocks, 104, "advances 6 full rows plus 8 blocks")
 assert_eq(mb_row_y, 48, "pauses on row y=48")
 assert_eq(mb_col_x, 64, "pauses at x=64 splitting cluster")
 assert_eq(pub, false, "not published mid-row")

 blocks, pub = draw_metaballs_budgeted(nil, function() return 0 end)
 assert_eq(blocks, 152, "finishes remaining 152 blocks")
 assert_eq(pub, true, "publishes cleanly on wrap")
 assert_eq(pget(58, 50), cfg.wax_core_col, "left half of split row preserved on resume")
 assert_eq(pget(70, 50), cfg.wax_core_col, "right half of split row rendered on resume")
end)
