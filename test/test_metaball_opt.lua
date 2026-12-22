-- test_metaball_opt: unit tests for baked pool buffer, bilinear 4x4, and CPU-budgeted stepping

local function _count_mismatches(x0, y0, x1, y1, balls)
 local m = 0
 for py = y0, y1 do
  for px = x0, x1 do
   if pget(px, py) != field_color(eval_field(px, py, balls)) then m += 1 end
  end
 end
 return m
end

local function _col_matches_tol(col, val, eps)
 if col == cfg.bg_col then
  return val < cfg.t_rim + eps
 elseif col == cfg.wax_rim_col then
  return val >= cfg.t_rim - eps and val < cfg.t_core + eps
 elseif col == cfg.wax_core_col then
  return val >= cfg.t_core - eps
 end
 return false
end

local function _count_mismatches_tol(x0, y0, x1, y1, balls, eps)
 local m = 0
 for py = y0, y1 do
  for px = x0, x1 do
   if not _col_matches_tol(pget(px, py), eval_field(px, py, balls), eps) then m += 1 end
  end
 end
 return m
end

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
 assert_eq(_count_mismatches(40, mb_pool_y0, 87, 127, all_balls), 0, "overlapped center upgrades monotonically to match eval_field")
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
