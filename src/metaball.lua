-- metaball: 16.16-safe field evaluation and coarse-to-fine banded renderer
mb_band = 0
mb_balls = nil
mb_groups = nil
mb_pool_cache = nil
mb_pool_y0 = 128

-- Returns normalization weight so f(q) = w * (1 - q)^3 equals 1.0 at radius r.
function field_weight()
 local m = cfg.bbox_mult
 local t = 1 - 1 / (m * m)
 return 1 / (t * t * t)
end

-- Precomputes compact-support inverse-extent factors and influence bbox.
function make_field_ball(x, y, rx, ry)
 ry = ry or rx
 if not rx or rx <= 0 or ry <= 0 then
  return {
   x = x, y = y, rx = 0, ry = 0,
   kx = 0, ky = 0, w = 0,
   x0 = 1, y0 = 1, x1 = 0, y1 = 0
  }
 end
 local m = cfg.bbox_mult
 local half_x = rx * m
 local half_y = ry * m
 return {
  x = x,
  y = y,
  rx = rx,
  ry = ry,
  kx = 1 / half_x,
  ky = 1 / half_y,
  w = field_weight(),
  x0 = flr(x - half_x),
  y0 = flr(y - half_y),
  x1 = ceil(x + half_x),
  y1 = ceil(y + half_y)
 }
end

-- Evaluates a single ball's compact-support field contribution at (px, py).
function ball_field(px, py, b)
 if b.w == nil then
  b = make_field_ball(b.x, b.y, b.rx or b.r, b.ry or b.r)
 end
 if b.w <= 0 or px < b.x0 or px > b.x1 or py < b.y0 or py > b.y1 then
  return 0
 end
 local sx = (px - b.x) * b.kx
 local sy = (py - b.y) * b.ky
 local q = sx * sx + sy * sy
 if q >= 1 then return 0 end
 local t = 1 - q
 return t * t * t * b.w
end

-- Sums field contributions from all precomputed balls at (px, py).
function eval_field(px, py, balls)
 local sum = 0
 for i = 1, #balls do
  local b = balls[i]
  if b.w > 0 and px >= b.x0 and px <= b.x1 and py >= b.y0 and py <= b.y1 then
   local sx = (px - b.x) * b.kx
   local sy = (py - b.y) * b.ky
   local q = sx * sx + sy * sy
   if q < 1 then
    local t = 1 - q
    sum += t * t * t * b.w
   end
  end
 end
 return sum
end

-- Maps a scalar field value to background, outer rim, or inner core color.
function field_color(val)
 if val >= cfg.t_core then
  return cfg.wax_core_col
 elseif val >= cfg.t_rim then
  return cfg.wax_rim_col
 else
  return cfg.bg_col
 end
end

-- Builds a flat list of precomputed field balls from clusters (with satellites) and base pool.
function build_metaballs(cluster_list, pool_list)
 cluster_list = cluster_list or clusters
 pool_list = pool_list or cfg.base_pool
 local balls = {}
 for c in all(cluster_list) do
  add(balls, make_field_ball(c.x, c.y, c.r, c.r))
  if c.sats != nil then
   for s in all(c.sats) do
    add(balls, make_field_ball(s.x, s.y, s.r, s.r))
   end
  end
 end
 for p in all(pool_list) do
  add(balls, make_field_ball(p.x, p.y, p.rx, p.ry))
 end
 return balls
end

-- Builds cluster groups pairing one combined influence bbox with parent + satellite balls.
function build_cluster_groups(cluster_list)
 cluster_list = cluster_list or clusters
 local groups = {}
 for c in all(cluster_list) do
  local pb = make_field_ball(c.x, c.y, c.r, c.r)
  local gballs = {pb}
  local x0, y0, x1, y1 = pb.x0, pb.y0, pb.x1, pb.y1
  if c.sats != nil then
   for s in all(c.sats) do
    local sb = make_field_ball(s.x, s.y, s.r, s.r)
    add(gballs, sb)
    if sb.w > 0 then
     if x0 > x1 then
      x0, y0, x1, y1 = sb.x0, sb.y0, sb.x1, sb.y1
     else
      if sb.x0 < x0 then x0 = sb.x0 end
      if sb.y0 < y0 then y0 = sb.y0 end
      if sb.x1 > x1 then x1 = sb.x1 end
      if sb.y1 > y1 then y1 = sb.y1 end
     end
    end
   end
  end
  add(groups, {x0 = x0, y0 = y0, x1 = x1, y1 = y1, balls = gballs})
 end
 return groups
end

-- Collects cluster groups whose combined influence bbox overlaps [x0, y0, x1, y1].
function collect_groups_in_rect(groups, x0, y0, x1, y1)
 local out = {}
 for i = 1, #groups do
  local g = groups[i]
  if bbox_overlaps(g, x0, y0, x1, y1) then
   add(out, g)
  end
 end
 return out
end

-- Returns true when a ball's influence bbox is non-empty and overlaps [x0, y0, x1, y1].
function bbox_overlaps(b, x0, y0, x1, y1)
 return b.x0 <= b.x1 and b.y0 <= b.y1 and
  b.x0 <= x1 and b.x1 >= x0 and b.y0 <= y1 and b.y1 >= y0
end

-- Collects active balls whose influence bbox overlaps [x0, y0, x1, y1].
function collect_balls_in_rect(balls, x0, y0, x1, y1)
 local out = {}
 for i = 1, #balls do
  local b = balls[i]
  if b.w > 0 and b.x0 <= x1 and b.x1 >= x0 and b.y0 <= y1 and b.y1 >= y0 then
   add(out, b)
  end
 end
 return out
end

-- Evaluates the summed field (plus optional cached pool) at a single corner.
local function _eval_corner(px, py, n, bx, by, kx, ky, fw, pool_cache)
 local pval = (pool_cache != nil and pool_cache[py] != nil) and pool_cache[py][px] or 0
 local csum = 0
 for i = 1, n do
  local sx = (px - bx[i]) * kx[i]
  local sy = (py - by[i]) * ky[i]
  local q = sx * sx + sy * sy
  if q < 1 then
   local t = 1 - q
   csum += t * t * t
  end
 end
 return pval + csum * fw
end

-- Renders a 4x4 (or clipped) sub-block at 1x1 pixel precision.
local function _render_subblock_1x1(
 qx0, qy0, qx1, qy1, n, bx, by, kx, ky, sy2,
 t_rim, t_core, rim_col, core_col, fw, pool_cache
)
 if n == 0 then
  if pool_cache == nil then return end
  for py = qy0, qy1 do
   local prow = pool_cache[py]
   if prow != nil then
    for px = qx0, qx1 do
     local sum = prow[px]
     if sum >= t_rim then
      pset(px, py, sum >= t_core and core_col or rim_col)
     end
    end
   end
  end
  return
 end

 if n == 1 then
  local b1x, b1y = bx[1], by[1]
  local k1x, k1y = kx[1], ky[1]
  for py = qy0, qy1 do
   local sy = (py - b1y) * k1y
   local sy2_1 = sy * sy
   local prow = pool_cache != nil and pool_cache[py] or nil
   for px = qx0, qx1 do
    local pval = prow != nil and prow[px] or 0
    local sum = pval
    if sy2_1 < 1 then
     local sx = (px - b1x) * k1x
     local q = sx * sx + sy2_1
     if q < 1 then
      local t = 1 - q
      sum += t * t * t * fw
     end
    end
    if sum >= t_rim then
     pset(px, py, sum >= t_core and core_col or rim_col)
    end
   end
  end
  return
 end

 for py = qy0, qy1 do
  for i = 1, n do
   local sy = (py - by[i]) * ky[i]
   sy2[i] = sy * sy
  end
  local prow = pool_cache != nil and pool_cache[py] or nil
  for px = qx0, qx1 do
   local pval = prow != nil and prow[px] or 0
   local csum = 0
   for i = 1, n do
    local sx = (px - bx[i]) * kx[i]
    local q = sx * sx + sy2[i]
    if q < 1 then
     local t = 1 - q
     csum += t * t * t
    end
   end
   local sum = pval + csum * fw
   if sum >= t_rim then
    pset(px, py, sum >= t_core and core_col or rim_col)
   end
  end
 end
end

-- Skips uniform empty quadrants, fast-fills solid core quadrants, or refines 1x1.
local function _render_quadrant(
 qx0, qy0, qx1, qy1, q00, q10, q01, q11,
 n, bx, by, kx, ky, sy2,
 t_skip_4, t_solid_4, t_rim, t_core, rim_col, core_col, fw, pool_cache
)
 if q00 < t_skip_4 and q10 < t_skip_4 and q01 < t_skip_4 and q11 < t_skip_4 then
  return
 end
 if q00 >= t_solid_4 and q10 >= t_solid_4 and q01 >= t_solid_4 and q11 >= t_solid_4 then
  rectfill(qx0, qy0, qx1, qy1, core_col)
  return
 end
 _render_subblock_1x1(
  qx0, qy0, qx1, qy1, n, bx, by, kx, ky, sy2,
  t_rim, t_core, rim_col, core_col, fw, pool_cache
 )
end

-- Precomputes static compact-support base-pool field values from pool_y0 to bottom.
function build_pool_cache(pool_list)
 pool_list = pool_list or cfg.base_pool
 local pool_balls = build_metaballs({}, pool_list)
 local bx, by, kx, ky, sy2 = {}, {}, {}, {}, {}
 local n = 0
 local min_y0 = cfg.screen_h
 for b in all(pool_balls) do
  if b.w > 0 then
   n += 1
   bx[n] = b.x
   by[n] = b.y
   kx[n] = b.kx
   ky[n] = b.ky
   if b.y0 < min_y0 then min_y0 = b.y0 end
  end
 end
 if n == 0 then
  return {vis_y0 = cfg.screen_h}, cfg.screen_h
 end

 local bs = cfg.block_size
 local pool_y0 = max(0, flr(min_y0 / bs) * bs)
 local cache = {}
 local w = cfg.screen_w - 1
 local h = cfg.screen_h - 1
 local fw = field_weight()
 local t_skip = cfg.t_skip
 local min_vis_y = cfg.screen_h

 for py = pool_y0, h do
  for i = 1, n do
   local sy = (py - by[i]) * ky[i]
   sy2[i] = sy * sy
  end
  local row = {}
  for px = 0, w do
   local csum = 0
   for i = 1, n do
    local sx = (px - bx[i]) * kx[i]
    local q = sx * sx + sy2[i]
    if q < 1 then
     local t = 1 - q
     csum += t * t * t
    end
   end
   local sum = csum * fw
   row[px] = sum
   if py < min_vis_y and sum >= t_skip then
    min_vis_y = py
   end
  end
  cache[py] = row
 end

 local vis_y0 = min_vis_y < cfg.screen_h and max(0, flr(min_vis_y / bs) * bs) or cfg.screen_h
 cache.vis_y0 = vis_y0
 return cache, vis_y0
end

-- Evaluates and renders a single 8x8 block using coarse-to-fine 8x8 -> 4x4 -> 1x1 subdivision.
local function _render_block_8x8(
 x0, y0, x1, y1, n, bx, by, kx, ky, sy2,
 t_skip, t_skip_4, t_rim, t_core, t_solid_4, t_solid,
 rim_col, core_col, fw, pool_cache
)
 local c00 = _eval_corner(x0, y0, n, bx, by, kx, ky, fw, pool_cache)
 local c10 = _eval_corner(x1, y0, n, bx, by, kx, ky, fw, pool_cache)
 local c01 = _eval_corner(x0, y1, n, bx, by, kx, ky, fw, pool_cache)
 local c11 = _eval_corner(x1, y1, n, bx, by, kx, ky, fw, pool_cache)

 if c00 < t_skip and c10 < t_skip and c01 < t_skip and c11 < t_skip then
  return
 elseif c00 >= t_solid and c10 >= t_solid and c01 >= t_solid and c11 >= t_solid then
  rectfill(x0, y0, x1, y1, core_col)
  return
 end

 local xm = min(x0 + 4, x1)
 local ym = min(y0 + 4, y1)
 local x_mid = min(x0 + 3, x1)
 local y_mid = min(y0 + 3, y1)
 local cm0 = _eval_corner(xm, y0, n, bx, by, kx, ky, fw, pool_cache)
 local c0m = _eval_corner(x0, ym, n, bx, by, kx, ky, fw, pool_cache)
 local cmm = _eval_corner(xm, ym, n, bx, by, kx, ky, fw, pool_cache)
 local c1m = _eval_corner(x1, ym, n, bx, by, kx, ky, fw, pool_cache)
 local cm1 = _eval_corner(xm, y1, n, bx, by, kx, ky, fw, pool_cache)

 _render_quadrant(
  x0, y0, x_mid, y_mid, c00, cm0, c0m, cmm,
  n, bx, by, kx, ky, sy2, t_skip_4, t_solid_4, t_rim, t_core, rim_col, core_col, fw, pool_cache
 )
 if xm <= x1 and x_mid < x1 then
  _render_quadrant(
   xm, y0, x1, y_mid, cm0, c10, cmm, c1m,
   n, bx, by, kx, ky, sy2, t_skip_4, t_solid_4, t_rim, t_core, rim_col, core_col, fw, pool_cache
  )
 end
 if ym <= y1 and y_mid < y1 then
  _render_quadrant(
   x0, ym, x_mid, y1, c0m, cmm, c01, cm1,
   n, bx, by, kx, ky, sy2, t_skip_4, t_solid_4, t_rim, t_core, rim_col, core_col, fw, pool_cache
  )
 end
 if xm <= x1 and ym <= y1 and x_mid < x1 and y_mid < y1 then
  _render_quadrant(
   xm, ym, x1, y1, cmm, c1m, cm1, c11,
   n, bx, by, kx, ky, sy2, t_skip_4, t_solid_4, t_rim, t_core, rim_col, core_col, fw, pool_cache
  )
 end
end

-- Renders one horizontal strip [y0, y1] of 8x8 -> 4x4 -> 1x1 blocks for cluster groups or flat balls.
function render_metaball_row(y0, y1, items, pool_cache)
 local has_vis_pool = pool_cache != nil and pool_cache.vis_y0 != nil and y1 >= pool_cache.vis_y0
 local is_groups = #items > 0 and items[1].balls != nil
 local row_items = {}

 if is_groups then
  for i = 1, #items do
   local g = items[i]
   if g.x0 <= g.x1 and g.y0 <= y1 and g.y1 >= y0 then
    add(row_items, g)
   end
  end
 else
  for i = 1, #items do
   local b = items[i]
   if b.w > 0 and b.y0 <= y1 and b.y1 >= y0 then
    add(row_items, b)
   end
  end
 end

 if #row_items == 0 and not has_vis_pool then return end

 local bs = cfg.block_size
 local w = cfg.screen_w - 1
 local t_skip = cfg.t_skip
 local t_skip_4 = cfg.t_skip_4
 local t_rim = cfg.t_rim
 local t_core = cfg.t_core
 local t_solid_4 = cfg.t_solid_4
 local t_solid = cfg.t_solid_core
 local rim_col = cfg.wax_rim_col
 local core_col = cfg.wax_core_col
 local fw = field_weight()
 local rn = #row_items
 local bx, by, kx, ky, sy2 = {}, {}, {}, {}, {}

 for x0 = 0, w, bs do
  local x1 = min(x0 + bs - 1, w)
  local n = 0

  if is_groups then
   for i = 1, rn do
    local g = row_items[i]
    if g.x0 <= x1 and g.x1 >= x0 then
     local gballs = g.balls
     for j = 1, #gballs do
      local b = gballs[j]
      if b.w > 0 and b.x0 <= x1 and b.x1 >= x0 and b.y0 <= y1 and b.y1 >= y0 then
       n += 1
       bx[n] = b.x
       by[n] = b.y
       kx[n] = b.kx
       ky[n] = b.ky
      end
     end
    end
   end
  else
   for i = 1, rn do
    local b = row_items[i]
    if b.x0 <= x1 and b.x1 >= x0 then
     n += 1
     bx[n] = b.x
     by[n] = b.y
     kx[n] = b.kx
     ky[n] = b.ky
    end
   end
  end

  if n > 0 or has_vis_pool then
   _render_block_8x8(
    x0, y0, x1, y1, n, bx, by, kx, ky, sy2,
    t_skip, t_skip_4, t_rim, t_core, t_solid_4, t_solid,
    rim_col, core_col, fw, pool_cache
   )
  end
 end
end

-- Renders the full 128x128 metaball field using 8x8 -> 1x1 coarse-to-fine blocks.
function draw_metaballs(balls)
 balls = balls or build_metaballs(clusters, cfg.base_pool)
 local bs = cfg.block_size
 local h = cfg.screen_h - 1
 for y0 = 0, h, bs do
  render_metaball_row(y0, min(y0 + bs - 1, h), balls, nil)
 end
end

-- Renders one interleaved band of 8x8 block rows into the spritesheet backbuffer.
function render_metaball_band(band, bands, items, pool_cache)
 local bs = cfg.block_size
 local w = cfg.screen_w - 1
 local h = cfg.screen_h - 1
 poke(0x5f55, 0x00)
 for y0 = band * bs, h, bands * bs do
  local y1 = min(y0 + bs - 1, h)
  rectfill(0, y0, w, y1, cfg.bg_col)
  render_metaball_row(y0, y1, items, pool_cache)
 end
 poke(0x5f55, 0x60)
end

-- Pre-renders frame 0 into the backbuffer and display buffer so startup is tear-free.
function init_metaball()
 mb_band = 0
 mb_pool_cache, mb_pool_y0 = build_pool_cache(cfg.base_pool)
 mb_groups = build_cluster_groups(clusters)
 for b = 0, cfg.render_bands - 1 do
  render_metaball_band(b, cfg.render_bands, mb_groups, mb_pool_cache)
 end
 memcpy(cfg.display_buf_addr, cfg.backbuffer_addr, cfg.screen_bytes)
end

-- Advances one render band per frame in off-screen RAM and blits the completed frame.
function draw_metaballs_banded()
 local bands = cfg.render_bands
 if mb_pool_cache == nil then
  mb_pool_cache, mb_pool_y0 = build_pool_cache(cfg.base_pool)
 end
 if mb_band == 0 or mb_groups == nil then
  mb_groups = build_cluster_groups(clusters)
 end
 render_metaball_band(mb_band, bands, mb_groups, mb_pool_cache)
 if mb_band == bands - 1 then
  memcpy(cfg.display_buf_addr, cfg.backbuffer_addr, cfg.screen_bytes)
 end
 mb_band = (mb_band + 1) % bands
 memcpy(cfg.screen_addr, cfg.display_buf_addr, cfg.screen_bytes)
end
