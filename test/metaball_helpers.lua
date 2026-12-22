-- metaball_helpers: reference field evaluators and render helpers for metaball unit tests

local function _ball_raw(px, py, b)
 if b.w <= 0 then return 0 end
 local hx = b.rx * cfg.bbox_mult
 local hy = b.ry * cfg.bbox_mult
 if abs(px - b.x) >= hx or abs(py - b.y) >= hy then
  return 0
 end
 local sx = (px - b.x) * b.kx
 local sy = (py - b.y) * b.ky
 local q = sx * sx + sy * sy
 if q >= 1 then return 0 end
 local t = 1 - q
 return t * t * t
end

function ball_field(px, py, b)
 if b.w == nil then
  b = make_field_ball(b.x, b.y, b.rx or b.r, b.ry or b.r)
 end
 return _ball_raw(px, py, b) * b.w
end

function eval_field(px, py, balls)
 local sum = 0
 for i = 1, #balls do
  sum += ball_field(px, py, balls[i])
 end
 return sum
end

local function _mix_groups(grp, gv, k)
 local best = 0
 for i = 1, k do
  local e = gv[i]
  local st = grp[i].stick
  if st != nil then
   for j = 1, k do
    if j != i then
     local s = st[grp[j].cluster]
     if s != nil then e += s * gv[j] end
    end
   end
  end
  if e > best then best = e end
 end
 return best
end

function eval_groups_field(px, py, groups, pool_cache)
 local pval = (pool_cache != nil and pool_cache[py] != nil) and pool_cache[py][px] or 0
 local ag, av, k = {}, {}, 0
 for g = 1, #groups do
  local grp = groups[g]
  if grp.x0 <= grp.x1 and px >= grp.x0 and px <= grp.x1 and py >= grp.y0 and py <= grp.y1 then
   local gsum = 0
   local gballs = grp.balls
   for i = 1, #gballs do
    gsum += _ball_raw(px, py, gballs[i])
   end
   if gsum > 0 then
    k += 1
    ag[k] = grp
    av[k] = gsum
   end
  end
 end
 return pval + _mix_groups(ag, av, k) * field_weight()
end

function field_color(val)
 if val >= cfg.t_core then
  return cfg.wax_core_col
 elseif val >= cfg.t_rim then
  return cfg.wax_rim_col
 else
  return cfg.bg_col
 end
end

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

function render_balls(balls)
 local x0, y0, x1, y1 = 1, 1, 0, 0
 for i = 1, #balls do
  local b = balls[i]
  if b.w > 0 then
   if x0 > x1 then
    x0, y0, x1, y1 = b.x0, b.y0, b.x1, b.y1
   else
    x0, y0 = min(x0, b.x0), min(y0, b.y0)
    x1, y1 = max(x1, b.x1), max(y1, b.y1)
   end
  end
 end
 local grp = {x0 = x0, y0 = y0, x1 = x1, y1 = y1, balls = balls}
 local bs = cfg.block_size
 local h = cfg.screen_h - 1
 for ry = 0, h, bs do
  render_metaball_row(ry, min(ry + bs - 1, h), {grp}, nil)
 end
end

function _col_matches_tol(col, val, eps)
 if col == cfg.bg_col then
  return val < cfg.t_rim + eps
 elseif col == cfg.wax_rim_col then
  return val >= cfg.t_rim - eps and val < cfg.t_core + eps
 elseif col == cfg.wax_core_col then
  return val >= cfg.t_core - eps
 end
 return false
end

function _count_mismatches(x0, y0, x1, y1, balls)
 local m = 0
 for py = y0, y1 do
  for px = x0, x1 do
   if pget(px, py) != field_color(eval_field(px, py, balls)) then m += 1 end
  end
 end
 return m
end

function _count_mismatches_tol(x0, y0, x1, y1, balls, eps)
 local m = 0
 for py = y0, y1 do
  for px = x0, x1 do
   if not _col_matches_tol(pget(px, py), eval_field(px, py, balls), eps) then m += 1 end
  end
 end
 return m
end

function _count_grp_mismatches(x0, y0, x1, y1, g, pc)
 local m = 0
 for py = y0, y1 do
  for px = x0, x1 do
   if pget(px, py) != field_color(eval_groups_field(px, py, g, pc)) then m += 1 end
  end
 end
 return m
end

function _count_grp_mismatches_tol(x0, y0, x1, y1, g, pc, eps)
 local m = 0
 for py = y0, y1 do
  for px = x0, x1 do
   if not _col_matches_tol(pget(px, py), eval_groups_field(px, py, g, pc), eps) then m += 1 end
  end
 end
 return m
end
