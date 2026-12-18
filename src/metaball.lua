-- metaball: 16.16-safe field evaluation and coarse preview renderer

-- Precomputes scaled inverse-radii factors to keep squaring within 16.16 range.
function make_field_ball(x, y, rx, ry)
 ry = ry or rx
 if not rx or rx <= 0 or ry <= 0 then
  return {
   x = x, y = y, rx = 0, ry = 0,
   kx = 0, ky = 0, sr2 = 0, min_d2 = 0,
   x0 = 1, y0 = 1, x1 = 0, y1 = 0
  }
 end
 local inv_s = 1 / cfg.dist_scale
 local r_min = min(rx, ry)
 local kx = (r_min / rx) * inv_s
 local ky = (r_min / ry) * inv_s
 local sr = r_min * inv_s
 local sr2 = sr * sr
 local min_d2 = sr2 / cfg.field_cap
 local m = cfg.bbox_mult
 local half_x = rx * m
 local half_y = ry * m
 return {
  x = x,
  y = y,
  rx = rx,
  ry = ry,
  kx = kx,
  ky = ky,
  sr2 = sr2,
  min_d2 = min_d2,
  x0 = flr(x - half_x),
  y0 = flr(y - half_y),
  x1 = ceil(x + half_x),
  y1 = ceil(y + half_y)
 }
end

-- Evaluates a single ball's field contribution at (px, py).
function ball_field(px, py, b)
 if b.sr2 == nil then
  b = make_field_ball(b.x, b.y, b.rx or b.r, b.ry or b.r)
 end
 if b.sr2 <= 0 then return 0 end
 local sx = (px - b.x) * b.kx
 local sy = (py - b.y) * b.ky
 local d2 = sx * sx + sy * sy
 if d2 <= b.min_d2 then return cfg.field_cap end
 return b.sr2 / d2
end

-- Sums field contributions from all precomputed balls at (px, py).
function eval_field(px, py, balls)
 local sum = 0
 local cap = cfg.field_cap
 for i = 1, #balls do
  local b = balls[i]
  if b.sr2 > 0 then
   local sx = (px - b.x) * b.kx
   local sy = (py - b.y) * b.ky
   local d2 = sx * sx + sy * sy
   if d2 <= b.min_d2 then
    sum += cap
   else
    sum += b.sr2 / d2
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

-- Builds a flat list of precomputed field balls from clusters and base pool.
function build_metaballs(cluster_list, pool_list)
 cluster_list = cluster_list or clusters
 pool_list = pool_list or cfg.base_pool
 local balls = {}
 for c in all(cluster_list) do
  add(balls, make_field_ball(c.x, c.y, c.r, c.r))
 end
 for p in all(pool_list) do
  add(balls, make_field_ball(p.x, p.y, p.rx, p.ry))
 end
 return balls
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
  if b.sr2 > 0 and b.x0 <= x1 and b.x1 >= x0 and b.y0 <= y1 and b.y1 >= y0 then
   add(out, b)
  end
 end
 return out
end

-- Evaluates the summed field over unpacked block arrays at a single corner.
local function _eval_corner(px, py, n, bx, by, kx, ky, sr2, md2, cap)
 local sum = 0
 for i = 1, n do
  local sx = (px - bx[i]) * kx[i]
  local sy = (py - by[i]) * ky[i]
  local d2 = sx * sx + sy * sy
  if d2 <= md2[i] then
   sum += cap
  else
   sum += sr2[i] / d2
  end
 end
 return sum
end

-- Renders one horizontal strip [y0, y1] of 8x8 blocks with 1x1 edge subdivision.
function render_metaball_row(y0, y1, balls)
 local row_balls = {}
 for i = 1, #balls do
  local b = balls[i]
  if b.sr2 > 0 and b.y0 <= y1 and b.y1 >= y0 then
   add(row_balls, b)
  end
 end
 if #row_balls == 0 then return end

 local bs = cfg.block_size
 local w = cfg.screen_w - 1
 local t_skip = cfg.t_skip
 local t_rim = cfg.t_rim
 local t_core = cfg.t_core
 local t_solid = cfg.t_solid_core
 local rim_col = cfg.wax_rim_col
 local core_col = cfg.wax_core_col
 local cap = cfg.field_cap
 local rn = #row_balls

 for x0 = 0, w, bs do
  local x1 = min(x0 + bs - 1, w)
  local bx, by, kx, ky, sr2, md2 = {}, {}, {}, {}, {}, {}
  local n = 0
  for i = 1, rn do
   local b = row_balls[i]
   if b.x0 <= x1 and b.x1 >= x0 then
    n += 1
    bx[n] = b.x
    by[n] = b.y
    kx[n] = b.kx
    ky[n] = b.ky
    sr2[n] = b.sr2
    md2[n] = b.min_d2
   end
  end

  if n > 0 then
   local c00 = _eval_corner(x0, y0, n, bx, by, kx, ky, sr2, md2, cap)
   local c10 = _eval_corner(x1, y0, n, bx, by, kx, ky, sr2, md2, cap)
   local c01 = _eval_corner(x0, y1, n, bx, by, kx, ky, sr2, md2, cap)
   local c11 = _eval_corner(x1, y1, n, bx, by, kx, ky, sr2, md2, cap)

   if c00 < t_skip and c10 < t_skip and c01 < t_skip and c11 < t_skip then
    -- Empty block: pre-cleared background
   elseif c00 >= t_solid and c10 >= t_solid and c01 >= t_solid and c11 >= t_solid then
    rectfill(x0, y0, x1, y1, core_col)
   else
    local sy2 = {}
    for py = y0, y1 do
     for i = 1, n do
      local sy = (py - by[i]) * ky[i]
      sy2[i] = sy * sy
     end
     for px = x0, x1 do
      local sum = 0
      for i = 1, n do
       local sx = (px - bx[i]) * kx[i]
       local d2 = sx * sx + sy2[i]
       if d2 <= md2[i] then
        sum += cap
       else
        sum += sr2[i] / d2
       end
      end
      if sum >= t_rim then
       pset(px, py, sum >= t_core and core_col or rim_col)
      end
     end
    end
   end
  end
 end
end

-- Renders the full 128x128 metaball field using 8x8 -> 1x1 coarse-to-fine blocks.
function draw_metaballs(balls)
 balls = balls or build_metaballs(clusters, cfg.base_pool)
 local bs = cfg.block_size
 local h = cfg.screen_h - 1
 for y0 = 0, h, bs do
  render_metaball_row(y0, min(y0 + bs - 1, h), balls)
 end
end
