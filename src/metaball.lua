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

-- Renders the metaball field across a coarse pixel grid with bbox culling.
function draw_metaballs(balls)
 balls = balls or build_metaballs(clusters, cfg.base_pool)
 local step = cfg.grid_step
 local step_m1 = step - 1
 local off = step_m1 * 0.5
 local t_rim = cfg.t_rim
 local t_core = cfg.t_core
 local rim_col = cfg.wax_rim_col
 local core_col = cfg.wax_core_col
 local cap = cfg.field_cap
 local w = cfg.screen_w - 1
 local h = cfg.screen_h - 1

 for y = 0, h, step do
  local y1 = min(y + step_m1, h)
  local bx, by, bx0, bx1, kx, ky, sr2, md2, sy2 = {}, {}, {}, {}, {}, {}, {}, {}, {}
  local rn = 0
  local py = y + off
  for i = 1, #balls do
   local b = balls[i]
   if b.sr2 > 0 and b.y0 <= y1 and b.y1 >= y then
    rn += 1
    bx[rn] = b.x
    by[rn] = b.y
    bx0[rn] = b.x0
    bx1[rn] = b.x1
    kx[rn] = b.kx
    ky[rn] = b.ky
    sr2[rn] = b.sr2
    md2[rn] = b.min_d2
    local sy = (py - b.y) * b.ky
    sy2[rn] = sy * sy
   end
  end
  if rn > 0 then
   for x = 0, w, step do
    local x1 = min(x + step_m1, w)
    local px = x + off
    local sum = 0
    for i = 1, rn do
     if bx0[i] <= x1 and bx1[i] >= x then
      local sx = (px - bx[i]) * kx[i]
      local d2 = sx * sx + sy2[i]
      if d2 <= md2[i] then
       sum += cap
      else
       sum += sr2[i] / d2
      end
     end
    end
    if sum >= t_rim then
     rectfill(x, y, x1, y1, sum >= t_core and core_col or rim_col)
    end
   end
  end
 end
end
